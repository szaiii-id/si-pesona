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
# MIGRATION (BARU)
# ==========================================
migrate-up:
	migrate -path backend/migrations -database "$(DATABASE_URL)" up

migrate-down:
	migrate -path backend/migrations -database "$(DATABASE_URL)" down

# ==========================================
# TESTING (SESUAI CI/CD)
# ==========================================
test: test-be test-fe

test-be:
	cd backend && go test -v ./...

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