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
# Buat database test kalau belum ada
test-db-create:
	@echo "→ Membuat database test '$(POSTGRES_TEST_DB)' kalau belum ada..."
	@docker exec sipesona-db psql -U $(POSTGRES_USER) -d postgres -tc \
		"SELECT 1 FROM pg_database WHERE datname = '$(POSTGRES_TEST_DB)'" | grep -q 1 \
		|| docker exec sipesona-db psql -U $(POSTGRES_USER) -d postgres -c "CREATE DATABASE $(POSTGRES_TEST_DB);"
	@echo "✓ Database test siap."

# Drop schema + migrate ulang di DB test
migrate-fresh-test: test-db-create
	@echo "⚠️  Dropping schema public di DB test '$(POSTGRES_TEST_DB)' (SEMUA DATA TEST AKAN HILANG)..."
	@docker exec sipesona-db psql -U $(POSTGRES_USER) -d $(POSTGRES_TEST_DB) -c "DROP SCHEMA IF EXISTS public CASCADE; CREATE SCHEMA public;"
	@echo "→ Running migrations di DB test..."
	@migrate -path backend/migrations -database "$(TEST_DATABASE_URL)" up
	@echo "✓ Database test fresh."

# Migrate DB test (tanpa drop)
migrate-up-test:
	@migrate -path backend/migrations -database "$(TEST_DATABASE_URL)" up
	@echo "✓ Migration DB test selesai."

migrate-down-test:
	@migrate -path backend/migrations -database "$(TEST_DATABASE_URL)" down 1
	@echo "✓ Rollback 1 migration DB test selesai."

# ==========================================
# TESTING (SESUAI CI/CD)
# ==========================================
# Jalankan test backend dengan DB test
test-be:
	@echo "→ Running test backend (DB: $(POSTGRES_TEST_DB))..."
	cd backend && TEST_DATABASE_URL="$(TEST_DATABASE_URL)" go test -v ./...

# Fresh DB test + test backend
test-be-fresh: migrate-fresh-test
	@echo "→ Running test backend (DB: $(POSTGRES_TEST_DB), fresh)..."
	cd backend && TEST_DATABASE_URL="$(TEST_DATABASE_URL)" go test -v ./...

# Jalankan semua test (backend + frontend)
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

.PHONY: dev dev-be dev-fe db-up db-down \
        migrate-up migrate-down migrate-fresh \
        migrate-up-test migrate-down-test migrate-fresh-test test-db-create \
        test test-be test-be-fresh test-fe \
        build run serve clean help