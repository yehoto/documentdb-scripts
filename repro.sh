#!/bin/bash
sudo rm -r /var/log/journal/*/*
sudo rm -rf /var/coredumps/*

pg_ctl -D /tmp/pgsql/data -l /tmp/pgsql/data/logfile stop || true
rm -rf /tmp/pgsql/data || true
# инициализация кластера
initdb -U postgres -k -D /tmp/pgsql/data \
    --locale-provider=libc \
    --encoding=UTF-8 \
    --locale=en_US.UTF-8

# добавляем нужные на данный момент параметры в postgresql.conf, например:
cat >> /tmp/pgsql/data/postgresql.conf << 'EOF'
shared_preload_libraries = 'citus, pg_cron, pg_documentdb_core, pg_documentdb, pg_documentdb_extended_rum, postgis-3, pg_documentdb_distributed, pageinspect'
client_encoding = 'UTF8'
max_connections = 300
documentdb_core.bsonUseEJson = on
documentdb.enableIndexOnlyScan = 'true'
documentdb.indexBuildsScheduledOnBgWorker = off
documentdb.disableExtendedRumExplainPlans = 'true'
documentdb.blockedRolePrefixList = 'documentdb,pg'
lc_messages = 'C'
lc_monetary = 'C'
lc_numeric = 'C'
lc_time = 'C'
EOF
cat > /tmp/pgsql/data/pg_hba.conf << 'EOF'
# TYPE  DATABASE        USER            ADDRESS                 METHOD
local   all             all                                     trust
host    all             all             127.0.0.1/32            trust
host    all             all             ::1/128                 trust
local   replication     all                                     trust
host    replication     all             127.0.0.1/32            trust
host    replication     all             ::1/128                 trust
EOF

pg_ctl -D /tmp/pgsql/data -l /tmp/pgsql/data/logfile start
psql -U postgres -c "CREATE USER $USER SUPERUSER" -c "CREATE DATABASE $USER;"
psql -U postgres -c "create extension documentdb_core cascade;"
psql -U postgres -c "create extension documentdb cascade;"
psql -U postgres -c "create extension citus;"
psql -U postgres -c "create extension documentdb_distributed;"
psql -U postgres -c "create extension pageinspect;"

psql -d postgres -U postgres -f my.sql >/dev/null
# или для pgreplay:
#for i in seq 1; do LD_LIBRARY_PATH=/opt/pgpro/ent-17/lib ~/pgreplay/pgreplay logmeow;if coredumpctl;then break;fi;done

if ls /var/coredumps/* >/dev/null 2>&1; then
#Или же при необходимости могут быть другие условия, например:
#if grep -q "VALGRINDERROR-BEGIN" /tmp/pgsql/data/pglog.log; then
#if grep -q "AddressSanitizer" /tmp/pgsql/data/pglog.log; then
#if grep -q "runtime error" /tmp/pgsql/data/pglog.log; then
    echo "coredump found"
    exit 0;
else
    echo "no coredump"
    exit 1;
fi