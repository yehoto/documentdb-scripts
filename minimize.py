#!/usr/bin/env python3
import sys
import subprocess
import shutil
import os
import math

def run_repro(repro_script):
    """Запускает repro.sh. True = баг есть (код 0)."""
    try:
        result = subprocess.run([repro_script], check=False)
        return result.returncode == 0
    except Exception as e:
        print(f"Ошибка: {e}", file=sys.stderr)
        return False

def count_lines(fname):
    with open(fname, 'r') as f:
        return sum(1 for _ in f)

def write_part(src, dst, start, end):
    """Копирует строки start..end (1-индексация) из src в dst."""
    with open(src, 'r') as fin, open(dst, 'w') as fout:
        for i, line in enumerate(fin, start=1):
            if start <= i <= end:
                fout.write(line)

def try_parts(sql_file, repro_script, backup, n_parts):
    """
    Разбивает backup на n_parts частей. Подставляет каждую часть в sql_file,
    запускает repro.sh. Если на какой-то части баг найден – оставляет sql_file
    равным этой части и возвращает True. Иначе – восстанавливает sql_file из backup и возвращает False.
    """
    total = count_lines(backup)
    if total == 0:
        return False
    part_size = math.ceil(total / n_parts)
    for idx in range(n_parts):
        lo = idx * part_size + 1
        hi = min((idx + 1) * part_size, total)
        if lo > hi:
            continue
        temp = sql_file + f".part{idx+1}"
        write_part(backup, temp, lo, hi)
        shutil.move(temp, sql_file)
        if run_repro(repro_script):
            print(f"Баг найден в части {idx+1} (строки {lo}-{hi}) при разбиении на {n_parts} частей.")
            return True
        # Не воспроизвёлся – восстанавливаем для следующей части
        shutil.copy2(backup, sql_file)
    return False

def minimize(sql_file, repro_script):
    backup = sql_file + ".bak"
    shutil.copy2(sql_file, backup)
    print(f"[*] Бэкап: {backup}")

    # Исходный файл должен вызывать баг
    if not run_repro(repro_script):
        print("[!] Исходный файл НЕ вызывает баг (repro вернул != 0).")
        return False

    total_lines = count_lines(sql_file)
    n = 2
    max_n = total_lines  # максимум – каждая строка отдельно

    while n <= max_n:
        print(f"[*] Пробуем разбить на {n} частей")
        if try_parts(sql_file, repro_script, backup, n):
            return True  # баг найден, файл оставлен равным найденной части
        n *= 2  # удваиваем число частей

    # Ни одна часть не воспроизвела баг
    print("[!] Ни при одном разбиении баг не найден. Восстанавливаем исходный файл.")
    shutil.copy2(backup, sql_file)
    return False

def main():
    if len(sys.argv) != 3:
        print("Использование: minimize.py <repro.sh> <test.sql>")
        sys.exit(1)
    repro_script = os.path.abspath(sys.argv[1])
    sql_file = os.path.abspath(sys.argv[2])
    if not os.path.isfile(repro_script):
        print(f"Не найден скрипт: {repro_script}")
        sys.exit(1)
    if not os.path.isfile(sql_file):
        print(f"Не найден SQL-файл: {sql_file}")
        sys.exit(1)

    success = minimize(sql_file, repro_script)
    sys.exit(0 if success else 1)

if __name__ == "__main__":
    main()