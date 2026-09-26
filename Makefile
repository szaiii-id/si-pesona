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

# Setup pertama kali (db + migrate + seed)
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

# ==========================================
# MIGRATION — DB DEVELOPMENT
# ==========================================
migrate-up:
	migrate -path backend/migrations -database "$(DATABASE_URL)" up

migrate-down:
	migrate -path backend/migrations -database "$(DATABASE_URL)" down 1

# Drop schema public + migrate ulang
migrate-fresh:
	@echo "⚠️  Dropping schema public (SEMUA DATA AKAN HILANG)..."
	@docker exec sipesona-db psql -U $(POSTGRES_USER) -d $(POSTGRES_DB) -c "DROP SCHEMA IF EXISTS public CASCADE; CREATE SCHEMA public;"
	@echo "→ Running migrations..."
	@migrate -path backend/migrations -database "$(DATABASE_URL)" up
	@echo "✓ Database fresh."

# ==========================================
# MIGRATION — DB TEST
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
# SEEDER — BOOTSTRAP ADMIN
# ==========================================
# Jalankan sekali saat pertama kali setup.
# Idempotent: kalau admin sudah ada, otomatis skip.
#
# Contoh:
#   make seed-admin
#   make seed-admin BOOTSTRAP_ADMIN_PASSWORD=Admin123!
seed-admin:
	@echo "→ Menjalankan seeder admin bootstrap (env=$(APP_ENV))..."
	cd backend && go run cmd/seed/main.go
	@echo "✓ Seeder selesai."

# Reset admin: hapus admin lama + jalankan seeder ulang
reset-admin:
	@echo "⚠️  Menghapus user admin dari DB dev..."
	@docker exec sipesona-db psql -U $(POSTGRES_USER) -d $(POSTGRES_DB) \
		-c "DELETE FROM users WHERE role = 'admin';"
	@echo "→ Menjalankan seeder ulang..."
	@$(MAKE) seed-admin
	@echo "✓ Admin di-reset."

# ==========================================
# TESTING (SESUAI CI/CD)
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
# BUILD PRODUCTION (SINGLE BINARY)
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

# ==========================================
# JALANKAN BINARY PRODUCTION
# ==========================================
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
	@echo "    make dev                  - Jalankan backend + frontend"
	@echo "    make dev-be               - Jalankan backend saja"
	@echo "    make dev-fe               - Jalankan frontend saja"
	@echo "    make dev-setup            - Setup dev (db + migrate + seed)"
	@echo ""
	@echo "  Database:"
	@echo "    make db-up                - Start docker postgres"
	@echo "    make db-down              - Stop docker postgres"
	@echo ""
	@echo "  Migration (Dev):"
	@echo "    make migrate-up           - Migrate DB dev"
	@echo "    make migrate-down         - Rollback 1 migration dev"
	@echo "    make migrate-fresh        - Drop + migrate DB dev"
	@echo ""
	@echo "  Migration (Test):"
	@echo "    make migrate-up-test      - Migrate DB test"
	@echo "    make migrate-down-test    - Rollback 1 migration test"
	@echo "    make migrate-fresh-test   - Drop + migrate DB test"
	@echo "    make test-db-create       - Buat database test kalau belum ada"
	@echo ""
	@echo "  Seeder:"
	@echo "    make seed-admin           - Bootstrap admin pertama (dev)"
	@echo "    make reset-admin          - Hapus + re-seed admin"
	@echo ""
	@echo "  Testing:"
	@echo "    make test-be              - Test backend (DB test)"
	@echo "    make test-be-fresh        - Fresh DB test + test backend"
	@echo "    make test-fe              - Test frontend"
	@echo "    make test                 - Test backend + frontend"
	@echo ""
	@echo "  Build:"
	@echo "    make build                - Build binary production"
	@echo "    make run                  - Jalankan binary"
	@echo "    make serve                - Build + run"
	@echo "    make clean                - Bersihkan hasil build"

.PHONY: dev dev-be dev-fe dev-setup db-up db-down \
        migrate-up migrate-down migrate-fresh \
        migrate-up-test migrate-down-test migrate-fresh-test test-db-create \
        seed-admin reset-admin \
        test test-be test-be-fresh test-fe \
        build run serve clean help