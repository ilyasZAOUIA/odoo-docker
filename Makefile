.PHONY: help init up down restart logs ps shell-odoo shell-db backup restore update clean

CYAN  := \033[36m
RESET := \033[0m

help: ## Afficher cette aide
	@grep -E '^[a-zA-Z_-]+:.*?## .*$$' $(MAKEFILE_LIST) \
		| awk 'BEGIN {FS = ":.*?## "}; {printf "  $(CYAN)%-12s$(RESET) %s\n", $$1, $$2}'

init: ## Générer config/odoo.conf à partir de .env
	@./scripts/init-config.sh

up: init ## Démarrer la stack
	docker compose up -d

down: ## Arrêter la stack (données conservées)
	docker compose down

restart: ## Redémarrer la stack
	docker compose restart

logs: ## Suivre les logs
	docker compose logs -f

ps: ## Statut et santé des conteneurs
	docker compose ps

shell-odoo: ## Shell dans le conteneur Odoo
	docker compose exec odoo bash

shell-db: ## Console psql
	docker compose exec db sh -c 'psql -U "$$POSTGRES_USER" -d "$$POSTGRES_DB"'

backup: ## Sauvegarder les bases et le filestore dans backups/
	@./backup.sh

restore: ## Restaurer (make restore DB=backups/db_x.sql.gz FS=backups/filestore_x.tar.gz)
	@./restore.sh $(DB) $(FS)

update: ## Mettre à jour les images et recréer les conteneurs
	docker compose pull
	docker compose up -d --force-recreate

clean: ## Supprimer conteneurs et réseaux orphelins (données conservées)
	docker compose down --remove-orphans
