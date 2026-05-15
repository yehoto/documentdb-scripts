#!/bin/bash
# run.sh – бесконечный цикл тестирования DocumentDB с мутациями, рандомной конфигурацией и проверкой coredump

set -euo pipefail

# Настройки (при необходимости измените)
DATA_DIR="$HOME/data18"
PORT=5432
PG_VERSION_USED=17
INNER_ITER=5                     # сколько внутренних итераций на один кластер
ALL_SQL_DIR="$HOME/all_sql_files"
MUTATOR_SCRIPT="./sql_mutator.py"
GEN_CONFIG_SCRIPT="./generate_documentdb_config.sh"

# Функция полного пересоздания кластера с новой конфигурацией DocumentDB
recreate_cluster() {
    echo "=== Пересоздание кластера и генерация свежих параметров DocumentDB ==="

    # Удаляем старые coredump и журналы
    sudo rm -rf /var/log/journal/*/* 2>/dev/null || true
    sudo rm -rf /var/lib/systemd/coredump/* 2>/dev/null || true

    # Останавливаем и удаляем старый кластер
    pg_ctl -D "$DATA_DIR" -l "$DATA_DIR/logfile" stop -m immediate 2>/dev/null || true
    sudo rm -rf "$DATA_DIR" || true

    # Создаём новый кластер через штатный скрипт DocumentDB
    PG_VERSION_USED="$PG_VERSION_USED" "$HOME/documentdb/scripts/start_oss_server.sh" \
        -d "$DATA_DIR" -p "$PORT" -x -r -c

    # Генерируем случайные параметры DocumentDB (и фиксированные логирующие)
    "$GEN_CONFIG_SCRIPT" > "$DATA_DIR/postgresql.auto.conf"

    # Перезапускаем кластер, чтобы применить новые параметры
    pg_ctl -D "$DATA_DIR" -l "$DATA_DIR/logfile" stop -m i
    pg_ctl -D "$DATA_DIR" -l "$DATA_DIR/logfile" start

    # Ждём, пока сервер поднимется
    for i in {1..10}; do
        pg_isready -p "$PORT" -q && break
        sleep 1
    done
    psql -d postgres -p "$PORT" -c "CREATE USER $USER SUPERUSER" 2>/dev/null || true
    psql -d postgres -p "$PORT" -c "CREATE DATABASE $USER" 2>/dev/null || true
    psql -d postgres -p "$PORT" -c "CREATE USER postgres WITH SUPERUSER" 2>/dev/null || true
    psql -d postgres -p "$PORT" -c "CREATE DATABASE regression" 2>/dev/null || true
}

# Бесконечный внешний цикл: каждый раз новый кластер и новый прогон внутренних итераций
while true; do
    recreate_cluster

    # Внутренние итерации (не пересоздают кластер)
    for iter in $(seq 1 "$INNER_ITER"); do
        echo "=== Внутренняя итерация $iter (кластер пересоздан, параметры новые) ==="

        # 1. Выбираем 9 случайных SQL-файлов и склеиваем в big.sql
        mapfile -t files < <(find "$ALL_SQL_DIR" -maxdepth 1 -name "*.sql" -type f | shuf -n 9)
        if [ ${#files[@]} -lt 9 ]; then
            echo " Недостаточно SQL-файлов в $ALL_SQL_DIR (нужно 9). Пропускаем итерацию."
            continue
        fi
        cat "${files[@]}" > big.sql
        echo " Склеен big.sql из 9 файлов"

        # 2. Генерируем 5 мутированных файлов (каждый запуск sql_mutator.py создаёт один файл)
        mutated_files=()
        for i in {1..5}; do
            # Захватываем путь к созданному файлу из вывода скрипта
            output=$("$MUTATOR_SCRIPT" big.sql | grep "Мутированный SQL сохранён" | awk '{print $NF}')
            if [ -n "$output" ]; then
                mutated_files+=("$output")
                echo "   мутированный файл $i: $output"
            else
                echo " Ошибка: sql_mutator.py не вернул путь к файлу"
                exit 1
            fi
        done

        # 3. Параллельный запуск psql для каждого мутированного файла
        pids=()
        for mfile in "${mutated_files[@]}"; do
            psql -d postgres -p "$PORT" -f "$mfile" >/dev/null 2>&1 &
            pids+=($!)
        done
        echo " Запущено 5 параллельных сессий psql"

        # 4. Ждём завершения всех фоновых процессов
        for pid in "${pids[@]}"; do
            wait "$pid" 2>/dev/null || true
        done
        echo "Все параллельные запросы выполнены"

        # 5. Проверяем появление coredump'а (файлы в /var/lib/systemd/coredump/)
        if ls /var/lib/systemd/coredump/* >/dev/null 2>&1; then
            echo " Обнаружен coredump! Завершаем работу."
            exit 0
        else
            echo " Coredump не найден, продолжаем."
        fi

        # Удаляем временные файлы (мутированные и big.sql)
        rm -f "${mutated_files[@]}" big.sql 2>/dev/null || true
    done

    echo " Внутренние итерации закончились без падения. Пересоздаём кластер и повторяем цикл."
done