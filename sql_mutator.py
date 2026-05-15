#!/usr/bin/env python3
"""
SQL Mutator: разбивает SQL-файл на случайные блоки, перемешивает,
случайно удаляет часть блоков, дублирует оставшиеся и сохраняет в /tmp/mutator/
"""

import os
import sys
import random
import re
import shutil
from datetime import datetime

def remove_comments_and_empty(content):
    """Удаляет SQL-комментарии (/* */, --, #) и пустые строки."""
    # Удаляем многострочные комментарии
    content = re.sub(r'/\*.*?\*/', '', content, flags=re.DOTALL)
    lines = []
    for line in content.splitlines():
        # Удаляем однострочные комментарии
        line = re.sub(r'--.*|#.*', '', line)
        if line.strip():
            lines.append(line.rstrip('\n'))
    return lines

def split_into_blocks(lines, min_block=1, max_block=10):
    """Разбивает список строк на случайные блоки (размером от min_block до max_block)."""
    blocks = []
    i = 0
    total = len(lines)
    while i < total:
        block_size = random.randint(min_block, min(max_block, total - i))
        block = lines[i:i+block_size]
        blocks.append(block)
        i += block_size
    return blocks

def mutate_blocks(blocks):
    """Перемешивает блоки, случайно удаляет часть, затем дублирует оставшиеся."""
    if not blocks:
        return []
    # Перемешиваем
    random.shuffle(blocks)
    # Вероятность удаления каждого блока (например, 30%)
    survived = [b for b in blocks if random.random() > 0.3]
    if not survived:
        # Если ничего не осталось, берём один случайный блок
        survived = [random.choice(blocks)]
    # Дублируем каждый выживший блок 1-5 раз
    duplicated = []
    for block in survived:
        repeats = random.randint(1, 5)
        duplicated.extend([block] * repeats)
    # Ещё раз перемешиваем результат
    random.shuffle(duplicated)
    return duplicated

def write_result(blocks, output_dir):
    """Собирает блоки в текст и сохраняет в файл с временной меткой."""
    lines = []
    for block in blocks:
        lines.extend(block)
        lines.append('')  # добавляем пустую строку между блоками для разделения
    # Убираем последнюю пустую строку, если она есть
    if lines and lines[-1] == '':
        lines.pop()
    content = '\n'.join(lines)
    timestamp = int(datetime.now().timestamp() * 1000)  # миллисекунды
    os.makedirs(output_dir, exist_ok=True)
    out_path = os.path.join(output_dir, f"{timestamp}.sql")
    with open(out_path, 'w') as f:
        f.write(content)
    return out_path

def main():
    if len(sys.argv) != 2:
        print("Использование: ./sql_mutator.py <input.sql>")
        sys.exit(1)

    input_file = os.path.abspath(sys.argv[1])
    if not os.path.isfile(input_file):
        print(f"Ошибка: файл {input_file} не найден")
        sys.exit(1)

    with open(input_file, 'r') as f:
        original_content = f.read()

    # 1. Удаляем комментарии и пустые строки
    lines = remove_comments_and_empty(original_content)
    if not lines:
        print("В файле нет значимых строк после удаления комментариев.")
        sys.exit(0)

    # 2. Разбиваем на случайные блоки
    blocks = split_into_blocks(lines)
    print(f"Создано {len(blocks)} блоков")

    # 3. Мутируем: перемешиваем, удаляем, дублируем
    mutated_blocks = mutate_blocks(blocks)
    print(f"После мутации осталось {len(mutated_blocks)} блоков")

    # 4. Сохраняем результат
    out_dir = "/tmp/mutator"
    out_path = write_result(mutated_blocks, out_dir)
    print(f"Мутированный SQL сохранён: {out_path}")

if __name__ == "__main__":
  main()