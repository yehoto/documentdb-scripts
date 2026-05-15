#!/bin/bash

echo "Выберите тип сборки и установки DocumentDB:"
echo "1) Без динамических анализаторов"
echo "2) С санитайзерами (ASan+UBSan)"
echo "3) С Valgrind"
read -p "Введите номер (1/2/3): " choice

# Переменные для общего блока
EXTRA_APT_PKG=""

case $choice in
    1)
        # Обычная сборка: никаких дополнительных флагов
        unset CPPFLAGS LDFLAGS ASAN_OPTIONS
        ;;
    2)
        # Санитайзеры
        export CPPFLAGS="-Og -fsanitize=address -fsanitize=undefined -fno-sanitize-recover=all -fno-sanitize=nonnull-attribute -fstack-protector"
        export LDFLAGS="-fsanitize=address -fsanitize=undefined -static-libasan"
        export ASAN_OPTIONS="detect_stack_use_after_return=0:detect_leaks=0:abort_on_error=1:disable_coredump=0:strict_string_checks=1:check_initialization_order=1:strict_init_order=1:detect_odr_violation=0"
        ;;
    3)
        # Valgrind
        export CPPFLAGS="-DUSE_VALGRIND -Og"
        export ASAN_OPTIONS="detect_stack_use_after_return=0:detect_leaks=0:abort_on_error=1:disable_coredump=0:strict_string_checks=1:check_initialization_order=1:strict_init_order=1:detect_odr_violation=0"
        EXTRA_APT_PKG="valgrind"
        ;;
    *)
        echo "Неверный выбор. Запустите скрипт снова и введите 1, 2 или 3."
        exit 1
        ;;
esac

# --- Общий блок для всех режимов ---
sudo apt install git build-essential libicu-dev flex bison pkg-config libreadline-dev zlib1g-dev libssl-dev libipc-run-perl curl cmake autoconf libtool libxml2-dev libgeos-dev libproj-dev $EXTRA_APT_PKG

export USER_HOME="$HOME"
export INSTALL_DEPENDENCIES_ROOT=$USER_HOME/documentdb-deps
export PGVERSION=17
export MAKE_PROGRAM=cmake

mkdir -p $INSTALL_DEPENDENCIES_ROOT
mkdir -p $USER_HOME/pgsql17

cd ~
git clone https://github.com/documentdb/documentdb.git
cd ~/documentdb/scripts

./install_setup_postgres.sh -v 17 -d $USER_HOME/pgsql17
export PG_CONFIG=$USER_HOME/pgsql17/bin/pg_config
export PATH=$USER_HOME/pgsql17/bin:$PATH

# модификации скриптов (одинаковы для всех)
sed -i '/function GetPostgresPath()/,/^}/c\
function GetPostgresPath()\
{\
  echo "$USER_HOME/pgsql17/bin"\
}' utils.sh

sed -i '16,25c\scriptDir="$USER_HOME/documentdb/scripts"' install_setup_postgis.sh
sed -i 's/citusVersion=$1/citusVersion=CITUS_13_VERSION/' install_setup_citus_core_oss.sh
# --- Зависимости и сборка (общие) ---
sudo -E ./install_setup_pcre2.sh
sudo -E ./install_setup_libbson.sh
sudo -E ./install_setup_intel_decimal_math_lib.sh
sudo -E ./install_setup_pgvector.sh
./install_setup_rum_oss.sh
./install_setup_pg_cron.sh
sudo -E ./install_setup_postgis.sh
sudo -E ./install_setup_citus_core_oss.sh
sudo -E ./install_setup_system_rows.sh

cd $USER_HOME/documentdb
make
make install

echo "Готово."