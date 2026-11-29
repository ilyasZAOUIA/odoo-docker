# Odoo Docker

[![CI](https://github.com/ilyasZAOUIA/odoo-docker/actions/workflows/ci.yml/badge.svg)](https://github.com/ilyasZAOUIA/odoo-docker/actions/workflows/ci.yml)

Déploiement d'**Odoo 17 + PostgreSQL 15** avec Docker Compose, en une commande sur une machine Linux vierge, avec sauvegarde et restauration de la base et du filestore.

La CI installe la stack de zéro à chaque push, crée une base, la sauvegarde, efface les données, restaure, puis vérifie que la base et les fichiers sont revenus.

## Architecture

```mermaid
flowchart LR
    user[Navigateur] -- ":8069" --> odoo[odoo-app<br/>odoo:17]
    odoo -- "réseau odoo-net" --> db[(odoo-db<br/>postgres:15)]
    odoo --- fs[(volume<br/>odoo-filestore)]
    db --- dbv[(volume<br/>odoo-db-data)]
    backup[backup.sh] -. "pg_dumpall + tar" .-> dir[backups/]
```

- **Secrets hors du dépôt** : `.env` (mots de passe) et `config/odoo.conf` sont générés localement et ignorés par git.
- **Healthchecks** : Odoo ne démarre qu'une fois PostgreSQL prêt, et chaque conteneur expose son état de santé (`make ps`).
- **Volumes nommés** (`odoo-db-data`, `odoo-filestore`) : les scripts de sauvegarde les montent directement, quel que soit le nom du dossier.

## Installation

### Machine vierge

Seul `curl` est nécessaire. Le script installe `git`, `make` et Docker si besoin, clone ce dépôt dans `~/odoo-docker`, génère des mots de passe aléatoires, démarre la stack et attend qu'Odoo réponde.

```bash
curl -fsSL https://raw.githubusercontent.com/ilyasZAOUIA/odoo-docker/main/install.sh | bash
```

Distributions prises en charge : Ubuntu, Debian, CentOS, RHEL, Rocky, AlmaLinux, Fedora, Arch, openSUSE. À exécuter avec un utilisateur qui a `sudo`, pas en root.

À la fin, le script affiche l'URL et le mot de passe maître à utiliser pour créer la première base.

### Installation manuelle

Prérequis : Docker avec le plugin Compose v2, `git`, `make`.

```bash
git clone https://github.com/ilyasZAOUIA/odoo-docker.git
cd odoo-docker
cp .env.example .env
nano .env          # remplacer les CHANGE_ME
make up
```

`make up` génère `config/odoo.conf` à partir de `.env`, puis démarre la stack. Odoo est ensuite disponible sur `http://localhost:8069`.

## Configuration

| Variable              | Rôle                                                         |
|-----------------------|--------------------------------------------------------------|
| `POSTGRES_DB`         | Base de maintenance PostgreSQL (`postgres` par défaut)       |
| `POSTGRES_USER`       | Utilisateur PostgreSQL, utilisé aussi par Odoo               |
| `POSTGRES_PASSWORD`   | Mot de passe PostgreSQL                                      |
| `ODOO_ADMIN_PASSWORD` | Mot de passe maître d'Odoo (gestion des bases), lettres et chiffres |
| `ODOO_PORT`           | Port exposé sur l'hôte (`8069` par défaut)                   |

Les modules personnalisés vont dans `addons/`, monté sur `/mnt/extra-addons`.

## Commandes

| Commande        | Action                                                   |
|-----------------|----------------------------------------------------------|
| `make up`       | Générer la configuration et démarrer la stack            |
| `make down`     | Arrêter la stack (les données sont conservées)           |
| `make restart`  | Redémarrer                                               |
| `make logs`     | Suivre les logs                                          |
| `make ps`       | Statut et santé des conteneurs                           |
| `make backup`   | Sauvegarder les bases et le filestore dans `backups/`    |
| `make restore DB=backups/db_x.sql.gz FS=backups/filestore_x.tar.gz` | Restaurer une sauvegarde |
| `make update`   | Mettre à jour les images et recréer les conteneurs       |
| `make shell-odoo` / `make shell-db` | Shell dans Odoo / console `psql`     |

## Sauvegarde et restauration

`backup.sh` produit deux fichiers horodatés dans `backups/` :

- `db_<date>.sql.gz` : `pg_dumpall --clean` de toutes les bases ;
- `filestore_<date>.tar.gz` : le contenu du volume `odoo-filestore` (pièces jointes, images).

Les 7 dernières sauvegardes de chaque type sont conservées. Pour une sauvegarde quotidienne, ajoutez par exemple à la crontab :

```cron
0 2 * * * cd ~/odoo-docker && ./backup.sh >> backups/backup.log 2>&1
```

`restore.sh` arrête Odoo, recrée les bases à partir du dump, remplace le filestore, puis redémarre Odoo. Il demande une confirmation, sauf avec `--yes`.

## Structure

```
.
├── install.sh               # installation complète sur machine vierge
├── docker-compose.yml       # services odoo + db, volumes, healthchecks
├── Makefile                 # commandes du quotidien
├── .env.example             # modèle de configuration
├── config/odoo.conf.example # modèle de configuration Odoo (rendu par make init)
├── scripts/init-config.sh   # génère config/odoo.conf depuis .env
├── backup.sh / restore.sh   # sauvegarde et restauration
├── addons/                  # modules personnalisés
└── .github/workflows/ci.yml # lint + installation + test de restauration
```

## Limites

- Configuration pensée pour un serveur unique, sans reverse proxy ni HTTPS : à placer derrière Nginx ou Caddy pour une exposition publique.
- `workers = 0` (mode threadé) : suffisant pour un petit nombre d'utilisateurs. Augmentez `workers` dans `config/odoo.conf.example` pour plus de charge.
- Les sauvegardes restent sur la même machine : copiez `backups/` ailleurs (rsync, stockage objet) pour une vraie reprise après sinistre.
