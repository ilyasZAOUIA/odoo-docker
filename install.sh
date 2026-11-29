#!/usr/bin/env bash
# =============================================================================
#  install.sh — Odoo 17 + PostgreSQL 15 with Docker Compose on a fresh machine
#  Supported: Ubuntu, Debian, CentOS, RHEL, Rocky, AlmaLinux, Fedora, Arch, openSUSE
#  Usage    : curl -fsSL https://raw.githubusercontent.com/ilyasZAOUIA/odoo-docker/main/install.sh | bash
#             or: bash install.sh
#
#  Installs git, make, curl and Docker if missing, clones this repository into
#  ~/odoo-docker, generates .env with random passwords, starts the stack and
#  waits until Odoo answers on /web/health.
# =============================================================================

set -euo pipefail
IFS=$'\n\t'

readonly REPO_URL="${ODOO_DOCKER_REPO:-https://github.com/ilyasZAOUIA/odoo-docker.git}"
readonly PROJECT_DIR="${ODOO_DOCKER_DIR:-${HOME}/odoo-docker}"
readonly ODOO_PORT="${ODOO_PORT:-8069}"

readonly RED='\033[0;31m' GREEN='\033[0;32m' YELLOW='\033[1;33m'
readonly BLUE='\033[0;34m' CYAN='\033[0;36m' BOLD='\033[1m' NC='\033[0m'

PKG_MANAGER=""
SUDO_KEEPALIVE_PID=""

log_info()  { echo -e "${GREEN}  ✔  $1${NC}"; }
log_warn()  { echo -e "${YELLOW}  ⚠  $1${NC}"; }
log_error() { echo -e "${RED}  ✖  $1${NC}" >&2; }
log_step()  { echo -e "\n${BOLD}${BLUE}━━━  $1${NC}"; }
fail()      { log_error "$1"; exit 1; }
command_exists() { command -v "$1" &>/dev/null; }
# 256 random bytes leave ~62 alphanumeric characters, so 24 are always available.
generate_password() { head -c 256 /dev/urandom | tr -dc 'A-Za-z0-9' | head -c 24; }

# -----------------------------------------------------------------------------
check_prerequisites() {
    log_step "Vérifications préalables"

    [[ "${EUID}" -ne 0 ]] || fail "Ne pas exécuter en root. Utilisez un utilisateur avec sudo."
    command_exists sudo   || fail "sudo est requis."

    log_warn "Droits sudo nécessaires pour l'installation."
    sudo -v || fail "Impossible d'obtenir les droits sudo."
    # Keep the sudo ticket alive for the whole run (default timeout is 15 min).
    ( while true; do sudo -n true; sleep 50; done ) 2>/dev/null &
    SUDO_KEEPALIVE_PID=$!
    trap 'kill "${SUDO_KEEPALIVE_PID}" 2>/dev/null || true' EXIT

    case "$(uname -m)" in
        x86_64|amd64|aarch64|arm64) log_info "Architecture : $(uname -m)" ;;
        *) fail "Architecture non supportée : $(uname -m)" ;;
    esac
}

detect_os() {
    log_step "Détection du système"
    [[ -f /etc/os-release ]] || fail "/etc/os-release introuvable."
    # shellcheck source=/dev/null
    source /etc/os-release
    local id="${ID:-unknown}" like="${ID_LIKE:-}"

    case "${id}" in
        ubuntu|debian|linuxmint|pop|raspbian) PKG_MANAGER="apt" ;;
        centos|rhel|rocky|almalinux)          PKG_MANAGER="dnf"; command_exists dnf || PKG_MANAGER="yum" ;;
        fedora)                               PKG_MANAGER="dnf" ;;
        arch|manjaro|endeavouros)             PKG_MANAGER="pacman" ;;
        opensuse*|sles)                       PKG_MANAGER="zypper" ;;
        *)
            if   [[ "${like}" == *debian* || "${like}" == *ubuntu* ]]; then PKG_MANAGER="apt"
            elif [[ "${like}" == *rhel*   || "${like}" == *fedora* ]]; then PKG_MANAGER="dnf"
            else fail "Distribution non supportée : ${id}"
            fi ;;
    esac
    log_info "${PRETTY_NAME:-${id}} — gestionnaire de paquets : ${PKG_MANAGER}"
}

pkg_install() {
    case "${PKG_MANAGER}" in
        apt)     sudo apt-get update -qq && sudo apt-get install -y -qq "$@" ;;
        dnf|yum) sudo "${PKG_MANAGER}" install -y -q "$@" ;;
        pacman)  sudo pacman -Sy --noconfirm --needed "$@" ;;
        zypper)  sudo zypper install -y "$@" ;;
    esac
}

install_base_tools() {
    log_step "Outils de base"
    local missing=() tool
    for tool in curl git make; do
        command_exists "${tool}" || missing+=("${tool}")
    done
    if [[ ${#missing[@]} -gt 0 ]]; then
        log_info "Installation de : ${missing[*]}"
        pkg_install "${missing[@]}"
    fi
    log_info "curl, git et make sont présents."
}

install_docker() {
    log_step "Docker"
    if ! command_exists docker; then
        case "${PKG_MANAGER}" in
            pacman) pkg_install docker docker-compose ;;
            zypper) pkg_install docker docker-compose ;;
            *)      curl -fsSL https://get.docker.com | sudo sh ;;   # official convenience script
        esac
        sudo systemctl enable --now docker
        sudo usermod -aG docker "${USER}"
        log_info "Utilisateur '${USER}' ajouté au groupe docker (effectif à la prochaine connexion)."
    fi

    # The docker group is not active in this shell yet, so use sudo for the rest of the script.
    sudo docker info &>/dev/null || { sudo systemctl start docker; sleep 3; }
    sudo docker info &>/dev/null || fail "Docker ne répond pas."
    sudo docker compose version &>/dev/null || fail "Plugin Docker Compose v2 introuvable."
    log_info "$(sudo docker --version) — Compose $(sudo docker compose version --short)"
}

fetch_project() {
    log_step "Récupération du projet"
    if [[ -d "${PROJECT_DIR}/.git" ]]; then
        log_info "Dépôt existant : mise à jour (${PROJECT_DIR})."
        git -C "${PROJECT_DIR}" pull --ff-only
    elif [[ -e "${PROJECT_DIR}" ]]; then
        fail "${PROJECT_DIR} existe et n'est pas un clone de ce dépôt. Déplacez-le ou définissez ODOO_DOCKER_DIR."
    else
        git clone --depth 1 "${REPO_URL}" "${PROJECT_DIR}"
    fi
}

generate_env() {
    log_step "Configuration"
    cd "${PROJECT_DIR}"
    if [[ -f .env ]]; then
        log_info ".env existant conservé."
    else
        sed -e "s/^POSTGRES_PASSWORD=.*/POSTGRES_PASSWORD=$(generate_password)/" \
            -e "s/^ODOO_ADMIN_PASSWORD=.*/ODOO_ADMIN_PASSWORD=$(generate_password)/" \
            -e "s/^ODOO_PORT=.*/ODOO_PORT=${ODOO_PORT}/" \
            .env.example > .env
        chmod 600 .env
        log_info ".env généré avec des mots de passe aléatoires."
    fi
    ./scripts/init-config.sh
}

start_stack() {
    log_step "Démarrage de la stack"
    cd "${PROJECT_DIR}"
    log_info "Téléchargement des images (~500 Mo)..."
    sudo docker compose pull --quiet
    sudo docker compose up -d
}

wait_for_odoo() {
    log_step "Attente d'Odoo"
    local url="http://localhost:${ODOO_PORT}/web/health" attempt
    for attempt in $(seq 1 72); do          # 72 × 5 s = 6 min
        if curl -fsS --max-time 3 "${url}" &>/dev/null; then
            echo ""
            log_info "Odoo répond après $((attempt * 5)) s."
            return 0
        fi
        printf "  ${YELLOW}⏳ %d/72${NC}\r" "${attempt}"
        sleep 5
    done
    echo ""
    fail "Odoo ne répond pas. Logs : cd ${PROJECT_DIR} && sudo docker compose logs odoo"
}

print_summary() {
    local ip admin
    ip=$(hostname -I 2>/dev/null | awk '{print $1}')
    admin=$(grep '^ODOO_ADMIN_PASSWORD=' "${PROJECT_DIR}/.env" | cut -d= -f2)

    echo -e "\n${GREEN}${BOLD}  ✔  Installation terminée${NC}\n"
    echo -e "  ${CYAN}Local  :${NC} http://localhost:${ODOO_PORT}"
    [[ -n "${ip}" ]] && echo -e "  ${CYAN}Réseau :${NC} http://${ip}:${ODOO_PORT}"
    echo -e "\n  Mot de passe maître (création de base) : ${BOLD}${admin}${NC}"
    echo -e "  Il est aussi dans ${PROJECT_DIR}/.env\n"
    echo -e "  Après reconnexion (groupe docker actif) : cd ${PROJECT_DIR} && make help\n"
}

main() {
    echo -e "${CYAN}${BOLD}\n  Odoo 17 + PostgreSQL 15 — installation automatisée\n${NC}"
    check_prerequisites
    detect_os
    install_base_tools
    install_docker
    fetch_project
    generate_env
    start_stack
    wait_for_odoo
    print_summary
}

main "$@"
