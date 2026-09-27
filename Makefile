ifneq (,$(wildcard ./.env))
    include .env
    export
endif

# ==========================================
# DEVELOPMENT LOKAL
# ==========================================
dev: db-up
	@echo "Mulai menjalankan Backend dan Frontend..."
	@make -j 2 dev-be dev-fe

dev-setup: db-up migrate-up seed-admin
	@echo "✓ Setup dev selesai. Sekarang jalankan: make dev"

dev-be:
	cd backend && go run cmd/api/main.go

dev-fe:
	cd frontend && bun run dev

# ==========================================
# DATABASE DOCKER
# ==========================================
db-up:
	docker compose up -d

db-down:
	docker compose down

# Reset total — hapus volume, init.sql jalan ulang (buat 4 DB)
db-reset:
	@echo "⚠️  Menghapus volume Docker — SEMUA DATA HILANG..."
	docker compose down -v
	docker compose up -d
	@echo "→ Tunggu Postgres siap..."
	@sleep 5
	@echo "✓ Container fresh. init.sql sudah create 4 DB."

# ==========================================
# MIGRATION — DB DEVELOPMENT
# ==========================================
migrate-up:
	migrate -path backend/migrations -database "$(DATABASE_URL)" up

migrate-down:
	migrate -path backend/migrations -database "$(DATABASE_URL)" down 1

migrate-fresh:
	@echo "⚠️  Dropping schema public (SEMUA DATA AKAN HILANG)..."
	@docker exec sipesona-db psql -U $(POSTGRES_USER) -d $(POSTGRES_DB) -c "DROP SCHEMA IF EXISTS public CASCADE; CREATE SCHEMA public;"
	@echo "→ Running migrations..."
	@migrate -path backend/migrations -database "$(DATABASE_URL)" up
	@echo "✓ Database fresh."

# ==========================================
# MIGRATION — DB TEST (SINGLE)
# ==========================================
test-db-create:
	@echo "→ Membuat database test '$(POSTGRES_TEST_DB)' kalau belum ada..."
	@docker exec sipesona-db psql -U $(POSTGRES_USER) -d postgres -tc \
		"SELECT 1 FROM pg_database WHERE datname = '$(POSTGRES_TEST_DB)'" | grep -q 1 \
		|| docker exec sipesona-db psql -U $(POSTGRES_USER) -d postgres -c "CREATE DATABASE $(POSTGRES_TEST_DB);"
	@echo "✓ Database test siap."

migrate-fresh-test: test-db-create
	@echo "⚠️  Dropping schema public di DB test '$(POSTGRES_TEST_DB)' (SEMUA DATA TEST AKAN HILANG)..."
	@docker exec sipesona-db psql -U $(POSTGRES_USER) -d $(POSTGRES_TEST_DB) -c "DROP SCHEMA IF EXISTS public CASCADE; CREATE SCHEMA public;"
	@echo "→ Running migrations di DB test..."
	@migrate -path backend/migrations -database "$(TEST_DATABASE_URL)" up
	@echo "✓ Database test fresh."

migrate-up-test:
	@migrate -path backend/migrations -database "$(TEST_DATABASE_URL)" up
	@echo "✓ Migration DB test selesai."

migrate-down-test:
	@migrate -path backend/migrations -database "$(TEST_DATABASE_URL)" down 1
	@echo "✓ Rollback 1 migration DB test selesai."

# ==========================================
# MIGRATION — MULTI DB TEST (UNTUK CI SHARD)
# ==========================================
# Buat 3 DB test (w1, w2, w3) dari .env
test-db-create-multi:
	@echo "→ Membuat 3 database test..."
	@docker exec sipesona-db psql -U $(POSTGRES_USER) -d postgres -tc \
		"SELECT 1 FROM pg_database WHERE datname = '$(POSTGRES_TEST_DB_W1)'" | grep -q 1 \
		|| docker exec sipesona-db psql -U $(POSTGRES_USER) -d postgres -c "CREATE DATABASE $(POSTGRES_TEST_DB_W1);"
	@echo "  ✓ $(POSTGRES_TEST_DB_W1)"
	@docker exec sipesona-db psql -U $(POSTGRES_USER) -d postgres -tc \
		"SELECT 1 FROM pg_database WHERE datname = '$(POSTGRES_TEST_DB_W2)'" | grep -q 1 \
		|| docker exec sipesona-db psql -U $(POSTGRES_USER) -d postgres -c "CREATE DATABASE $(POSTGRES_TEST_DB_W2);"
	@echo "  ✓ $(POSTGRES_TEST_DB_W2)"
	@docker exec sipesona-db psql -U $(POSTGRES_USER) -d postgres -tc \
		"SELECT 1 FROM pg_database WHERE datname = '$(POSTGRES_TEST_DB_W3)'" | grep -q 1 \
		|| docker exec sipesona-db psql -U $(POSTGRES_USER) -d postgres -c "CREATE DATABASE $(POSTGRES_TEST_DB_W3);"
	@echo "  ✓ $(POSTGRES_TEST_DB_W3)"
	@echo "✓ 3 database test siap."

migrate-up-test-multi:
	@echo "→ Migrate 3 DB test..."
	@migrate -path backend/migrations -database "$(TEST_DATABASE_URL_W1)" up
	@echo "  ✓ w1"
	@migrate -path backend/migrations -database "$(TEST_DATABASE_URL_W2)" up
	@echo "  ✓ w2"
	@migrate -path backend/migrations -database "$(TEST_DATABASE_URL_W3)" up
	@echo "  ✓ w3"
	@echo "✓ Semua DB test ter-migrate."

migrate-fresh-test-multi: test-db-create-multi
	@echo "⚠️  Dropping schema public di 3 DB test..."
	@docker exec sipesona-db psql -U $(POSTGRES_USER) -d $(POSTGRES_TEST_DB_W1) -c "DROP SCHEMA IF EXISTS public CASCADE; CREATE SCHEMA public;"
	@echo "  ✓ $(POSTGRES_TEST_DB_W1) dropped"
	@docker exec sipesona-db psql -U $(POSTGRES_USER) -d $(POSTGRES_TEST_DB_W2) -c "DROP SCHEMA IF EXISTS public CASCADE; CREATE SCHEMA public;"
	@echo "  ✓ $(POSTGRES_TEST_DB_W2) dropped"
	@docker exec sipesona-db psql -U $(POSTGRES_USER) -d $(POSTGRES_TEST_DB_W3) -c "DROP SCHEMA IF EXISTS public CASCADE; CREATE SCHEMA public;"
	@echo "  ✓ $(POSTGRES_TEST_DB_W3) dropped"
	@$(MAKE) migrate-up-test-multi
	@echo "✓ 3 DB test fresh."

# ==========================================
# SEEDER — BOOTSTRAP ADMIN
# ==========================================
seed-admin:
	@echo "→ Menjalankan seeder admin bootstrap (env=$(APP_ENV))..."
	cd backend && go run cmd/seed/main.go
	@echo "✓ Seeder selesai."

reset-admin:
	@echo "⚠️  Menghapus user admin dari DB dev..."
	@docker exec sipesona-db psql -U $(POSTGRES_USER) -d $(POSTGRES_DB) \
		-c "DELETE FROM users WHERE role = 'admin';"
	@echo "→ Menjalankan seeder ulang..."
	@$(MAKE) seed-admin
	@echo "✓ Admin di-reset."

# ==========================================
# TESTING
# ==========================================
test-be:
	@echo "→ Running test backend (DB: $(POSTGRES_TEST_DB))..."
	cd backend && TEST_DATABASE_URL="$(TEST_DATABASE_URL)" go test -v ./...

test-be-fresh: migrate-fresh-test
	@echo "→ Running test backend (DB: $(POSTGRES_TEST_DB), fresh)..."
	cd backend && TEST_DATABASE_URL="$(TEST_DATABASE_URL)" go test -v ./...

test: test-be test-fe

test-fe:
	cd frontend && bun test

# ==========================================
# BUILD PRODUCTION
# ==========================================
build:
	@echo "1. Build Frontend SvelteKit..."
	cd frontend && bun run build
	@echo "2. Memindahkan hasil build ke folder embed backend..."
	rm -rf backend/embed/dist
	cp -r frontend/build backend/embed/dist
	@echo "3. Compile Golang Single Binary..."
	cd backend && CGO_ENABLED=0 GOOS=linux go build -o ../bin/si-pesona cmd/api/main.go
	@echo "SELESAI! File siap deploy ada di folder bin/"

run:
	@echo "Menjalankan binary dari ./bin/si-pesona..."
	@./bin/si-pesona

serve: build run

# ==========================================
# CLEAN
# ==========================================
clean:
	@echo "Membersihkan hasil build..."
	@rm -rf bin/si-pesona
	@rm -rf frontend/build
	@rm -rf frontend/.svelte-kit
	@rm -rf backend/embed/dist
	@echo "✓ Bersih."

# ==========================================
# HELP
# ==========================================
help:
	@echo "Available commands:"
	@echo ""
	@echo "  Development:"
	@echo "    make dev                    - Jalankan backend + frontend"
	@echo "    make dev-be                 - Jalankan backend saja"
	@echo "    make dev-fe                 - Jalankan frontend saja"
	@echo "    make dev-setup              - Setup dev (db + migrate + seed)"
	@echo ""
	@echo "  Database:"
	@echo "    make db-up                  - Start docker postgres"
	@echo "    make db-down                - Stop docker postgres"
	@echo "    make db-reset               - Reset volume + create 4 DB"
	@echo ""
	@echo "  Migration (Dev):"
	@echo "    make migrate-up             - Migrate DB dev"
	@echo "    make migrate-down           - Rollback 1 migration dev"
	@echo "    make migrate-fresh          - Drop + migrate DB dev"
	@echo ""
	@echo "  Migration (Test — Single):"
	@echo "    make migrate-up-test        - Migrate DB test"
	@echo "    make migrate-down-test      - Rollback 1 migration test"
	@echo "    make migrate-fresh-test     - Drop + migrate DB test"
	@echo "    make test-db-create         - Buat DB test kalau belum ada"
	@echo ""
	@echo "  Migration (Test — Multi):"
	@echo "    make test-db-create-multi   - Buat 3 DB test (w1, w2, w3)"
	@echo "    make migrate-up-test-multi  - Migrate 3 DB test"
	@echo "    make migrate-fresh-test-multi - Fresh 3 DB test"
	@echo ""
	@echo "  Seeder:"
	@echo "    make seed-admin             - Bootstrap admin pertama (dev)"
	@echo "    make reset-admin            - Hapus + re-seed admin"
	@echo ""
	@echo "  Testing:"
	@echo "    make test-be                - Test backend (DB test)"
	@echo "    make test-be-fresh          - Fresh DB test + test backend"
	@echo "    make test-fe                - Test frontend"
	@echo "    make test                   - Test backend + frontend"
	@echo ""
	@echo "  Build:"
	@echo "    make build                  - Build binary production"
	@echo "    make run                    - Jalankan binary"
	@echo "    make serve                  - Build + run"
	@echo "    make clean                  - Bersihkan hasil build"

.PHONY: dev dev-be dev-fe dev-setup db-up db-down db-reset \
        migrate-up migrate-down migrate-fresh \
        migrate-up-test migrate-down-test migrate-fresh-test test-db-create \
        test-db-create-multi migrate-up-test-multi migrate-fresh-test-multi \
        seed-admin reset-admin \
        test test-be test-be-fresh test-fe \
        build run serve clean help