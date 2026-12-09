#!/usr/bin/env bash
# Script interactif pour remplacer une branche Git par une autre (Arch Linux / Linux)

# Si lancé par double-clic depuis un gestionnaire de fichiers (pas de terminal interactif),
# relancer automatiquement dans un terminal installé sur Arch Linux.
if [ ! -t 0 ]; then
    SCRIPT_ABS="$(readlink -f "$0")"
    for term in "${TERMINAL:-}" konsole kitty alacritty ghostty wezterm foot gnome-terminal xfce4-terminal mate-terminal lxterminal xterm; do
        [ -n "$term" ] || continue
        if command -v "$term" >/dev/null 2>&1; then
            term_base="$(basename "$term")"
            case "$term_base" in
                gnome-terminal)
                    exec "$term" -- bash "$SCRIPT_ABS" "$@"
                    ;;
                kitty)
                    exec "$term" bash "$SCRIPT_ABS" "$@"
                    ;;
                wezterm)
                    exec "$term" start -- bash "$SCRIPT_ABS" "$@"
                    ;;
                *)
                    exec "$term" -e bash "$SCRIPT_ABS" "$@"
                    ;;
            esac
        fi
    done
    echo "ERREUR : Aucun émulateur de terminal trouvé. Lance ce script depuis un terminal : ./$(basename "$0")" >&2
    exit 1
fi

set -u

# Couleurs ANSI
CYAN='\033[1;36m'
GREEN='\033[1;32m'
YELLOW='\033[1;33m'
RED='\033[1;31m'
GRAY='\033[0;90m'
WHITE='\033[1;37m'
RESET='\033[0m'

pause_exit() {
    local code="${1:-0}"
    echo ""
    read -r -p "Appuie sur Entrée pour fermer..." _ || true
    exit "$code"
}

get_commit_summary() {
    local ref="$1"
    local info
    info="$(git -c core.quotepath=false log -1 --format="%h | %s (%cr)" "$ref" 2>/dev/null || true)"
    if [ -n "$info" ]; then
        printf '%s' "$info"
    else
        printf '(inconnu)'
    fi
}

is_yes() {
    local ans="${1:-}"
    [[ "$ans" =~ ^[[:space:]]*([oO]|[oO][uU][iI]|[yY]|[yY][eE][sS])[[:space:]]*$ ]]
}

SCRIPT_DIR="$(cd "$(dirname "$(readlink -f "$0")")" && pwd)"
cd "$SCRIPT_DIR" || pause_exit 1

# Vérifier que git est installé
if ! command -v git >/dev/null 2>&1; then
    printf "${RED}ERREUR : Git n'est pas installé (sudo pacman -S git).${RESET}\n"
    pause_exit 1
fi

# Vérifier qu'on est dans un dépôt Git
REPO_ROOT="$(git rev-parse --show-toplevel 2>/dev/null || true)"
if [ -z "$REPO_ROOT" ]; then
    printf "${RED}ERREUR : Ce script doit se trouver dans un dépôt Git.${RESET}\n"
    pause_exit 1
fi
cd "$REPO_ROOT" || pause_exit 1
REPO_NAME="$(basename "$REPO_ROOT")"

printf "${CYAN}==============================================================${RESET}\n"
printf "${CYAN}  REMPLACEMENT DE BRANCHE GIT - %s (Linux)${RESET}\n" "$REPO_NAME"
printf "${CYAN}==============================================================${RESET}\n\n"

# 1. Fetch depuis origin
HAS_ORIGIN=0
if git remote get-url origin >/dev/null 2>&1; then
    HAS_ORIGIN=1
    printf "${GRAY}Synchronisation avec le dépôt distant (git fetch --all --prune)...${RESET}\n"
    if ! git fetch --all --prune; then
        echo ""
        printf "${YELLOW}ATTENTION : Impossible de contacter GitHub (origin).${RESET}\n"
        read -r -p "Veux-tu continuer uniquement en local sans push ? (o/N) : " cont
        if ! is_yes "$cont"; then
            printf "${YELLOW}Opération annulée.${RESET}\n"
            pause_exit 1
        fi
        HAS_ORIGIN=0
    fi
    echo ""
fi

# 2. Détecter la branche actuelle
CURRENT_BRANCH="$(git symbolic-ref --short HEAD 2>/dev/null || true)"
if [ -z "$CURRENT_BRANCH" ]; then
    printf "${YELLOW}Branche actuelle : (HEAD détaché)${RESET}\n"
else
    printf "Branche actuelle : ${GREEN}%s${RESET}\n" "$CURRENT_BRANCH"
fi

# 3. Vérifier l'état du répertoire de travail
TRACKED_DIRTY="$(git -c core.quotepath=false status --porcelain --untracked-files=no 2>/dev/null || true)"
ALL_DIRTY="$(git -c core.quotepath=false status --porcelain 2>/dev/null || true)"

if [ -n "$ALL_DIRTY" ]; then
    echo ""
    printf "${YELLOW}ATTENTION : Tu as des modifications locales non commitées :${RESET}\n"
    git -c core.quotepath=false status --short
fi

# 4. Récupérer toutes les branches (locales + origin)
declare -A LOCAL_MAP=()
declare -A REMOTE_MAP=()
declare -a BRANCHES=()

while IFS= read -r ref; do
    [ -n "$ref" ] || continue
    name="${ref#refs/heads/}"
    if [ -z "${LOCAL_MAP[$name]+x}" ]; then
        LOCAL_MAP["$name"]=1
        BRANCHES+=("$name")
    fi
done < <(git for-each-ref --format='%(refname)' refs/heads 2>/dev/null)

while IFS= read -r ref; do
    [ -n "$ref" ] || continue
    name="${ref#refs/remotes/origin/}"
    [ "$name" = "HEAD" ] && continue
    REMOTE_MAP["$name"]=1
    if [ -z "${LOCAL_MAP[$name]+x}" ]; then
        BRANCHES+=("$name")
    fi
done < <(git for-each-ref --format='%(refname)' refs/remotes/origin 2>/dev/null)

if [ "${#BRANCHES[@]}" -lt 2 ]; then
    echo ""
    printf "${RED}ERREUR : Il faut au moins 2 branches dans le dépôt pour effectuer un remplacement.${RESET}\n"
    pause_exit 1
fi

# Afficher la liste des branches avec leur état
echo ""
printf "${WHITE}Branches disponibles :${RESET}\n"
for i in "${!BRANCHES[@]}"; do
    b="${BRANCHES[$i]}"
    in_local=0
    in_remote=0
    [ -n "${LOCAL_MAP[$b]+x}" ] && in_local=1
    [ -n "${REMOTE_MAP[$b]+x}" ] && in_remote=1

    tag=""
    if [ "$b" = "$CURRENT_BRANCH" ]; then
        tag=" (actuelle)"
    fi

    display_ref=""
    sync_note=""
    if [ "$in_local" -eq 1 ] && [ "$in_remote" -eq 1 ]; then
        counts="$(git rev-list --left-right --count "refs/heads/$b...refs/remotes/origin/$b" 2>/dev/null || echo "0 0")"
        read -r ahead behind <<< "$counts"
        ahead="${ahead:-0}"
        behind="${behind:-0}"

        if [ "$ahead" -eq 0 ] && [ "$behind" -gt 0 ]; then
            display_ref="refs/remotes/origin/$b"
            sync_note=" [origin/$b : +$behind commit(s) vs local]"
        elif [ "$ahead" -gt 0 ] && [ "$behind" -eq 0 ]; then
            display_ref="refs/heads/$b"
            sync_note=" [local : +$ahead commit(s) non pushés]"
        elif [ "$ahead" -gt 0 ] && [ "$behind" -gt 0 ]; then
            display_ref="refs/heads/$b"
            sync_note=" [divergé : local +$ahead / origin +$behind]"
        else
            display_ref="refs/heads/$b"
        fi
    elif [ "$in_local" -eq 1 ]; then
        display_ref="refs/heads/$b"
        sync_note=" [local uniquement]"
    else
        display_ref="refs/remotes/origin/$b"
        sync_note=" [distant origin uniquement]"
    fi

    summary="$(get_commit_summary "$display_ref")"
    num=$((i + 1))
    printf "  ${CYAN}[%d]${RESET} ${WHITE}%s%s${RESET} ${GRAY}- %s${RESET}" "$num" "$b" "$tag" "$summary"
    if [ -n "$sync_note" ]; then
        printf "${YELLOW}%s${RESET}\n" "$sync_note"
    else
        printf "\n"
    fi
done

echo ""
printf "${GRAY}--------------------------------------------------------------${RESET}\n"
printf "${GRAY}Exemple : pour repartir du main sur ta branche 'luck',${RESET}\n"
printf "${GRAY}  -> Branche à REMPLACER : luck${RESET}\n"
printf "${GRAY}  -> Remplacée PAR       : main${RESET}\n"
printf "${GRAY}Exemple : pour pousser ton travail de 'luck' sur 'main',${RESET}\n"
printf "${GRAY}  -> Branche à REMPLACER : main${RESET}\n"
printf "${GRAY}  -> Remplacée PAR       : luck${RESET}\n"
printf "${GRAY}--------------------------------------------------------------${RESET}\n\n"

# Fonction de sélection de branche
SELECTED_BRANCH=""
resolve_branch_selection() {
    local prompt="$1"
    local forbidden="${2:-}"
    local raw input chosen idx b

    while true; do
        if ! read -r -p "$prompt : " raw; then
            SELECTED_BRANCH=""
            return 1
        fi
        # Trim leading/trailing spaces
        input="$(printf '%s' "$raw" | sed 's/^[[:space:]]*//;s/[[:space:]]*$//')"
        if [ -z "$input" ]; then
            printf "  ${YELLOW}Merci d'entrer un numéro ou un nom de branche.${RESET}\n"
            continue
        fi
        if [[ "$input" =~ ^[qQ]([uU][iI][tT]([tT][eE][rR])?)?$ ]]; then
            SELECTED_BRANCH=""
            return 1
        fi

        chosen=""
        if [[ "$input" =~ ^[0-9]+$ ]]; then
            idx=$((10#$input))
            if [ "$idx" -ge 1 ] && [ "$idx" -le "${#BRANCHES[@]}" ]; then
                chosen="${BRANCHES[$((idx - 1))]}"
            else
                printf "  ${RED}Numéro invalide. Choisis un nombre entre 1 et %d.${RESET}\n" "${#BRANCHES[@]}"
                continue
            fi
        else
            # Correspondance exacte d'abord
            for b in "${BRANCHES[@]}"; do
                if [ "$b" = "$input" ]; then
                    chosen="$b"
                    break
                fi
            done
            # Sinon correspondance insensible à la casse
            if [ -z "$chosen" ]; then
                for b in "${BRANCHES[@]}"; do
                    if [ "${b,,}" = "${input,,}" ]; then
                        chosen="$b"
                        break
                    fi
                done
            fi
            if [ -z "$chosen" ]; then
                printf "  ${RED}Branche '%s' introuvable. Choisis un numéro ou un nom dans la liste ci-dessus.${RESET}\n" "$input"
                continue
            fi
        fi

        if [ -n "$forbidden" ] && [ "$chosen" = "$forbidden" ]; then
            printf "  ${RED}La branche source et la branche cible ne peuvent pas être identiques ('%s').${RESET}\n" "$chosen"
            continue
        fi

        SELECTED_BRANCH="$chosen"
        return 0
    done
}

# 5. Demander la branche cible (à remplacer) et la branche source (qui remplace)
if ! resolve_branch_selection "1. Quelle branche veux-tu PRENDRE pour la REMPLACER (branche qui sera écrasée) ? [numéro/nom ou 'q']"; then
    printf "${YELLOW}Opération annulée.${RESET}\n"
    pause_exit 0
fi
TARGET_BRANCH="$SELECTED_BRANCH"

if ! resolve_branch_selection "2. Par quelle branche veux-tu remplacer '$TARGET_BRANCH' (branche SOURCE à copier) ? [numéro/nom ou 'q']" "$TARGET_BRANCH"; then
    printf "${YELLOW}Opération annulée.${RESET}\n"
    pause_exit 0
fi
SOURCE_BRANCH="$SELECTED_BRANCH"

# 6. Déterminer la référence exacte pour la branche SOURCE
SRC_LOCAL=0
SRC_REMOTE=0
[ -n "${LOCAL_MAP[$SOURCE_BRANCH]+x}" ] && SRC_LOCAL=1
[ -n "${REMOTE_MAP[$SOURCE_BRANCH]+x}" ] && SRC_REMOTE=1

SOURCE_REF=""
SOURCE_LABEL=""

if [ "$SRC_LOCAL" -eq 1 ] && [ "$SRC_REMOTE" -eq 1 ]; then
    counts="$(git rev-list --left-right --count "refs/heads/$SOURCE_BRANCH...refs/remotes/origin/$SOURCE_BRANCH" 2>/dev/null || echo "0 0")"
    read -r ahead behind <<< "$counts"
    ahead="${ahead:-0}"
    behind="${behind:-0}"

    if [ "$ahead" -eq 0 ] && [ "$behind" -gt 0 ]; then
        SOURCE_REF="refs/remotes/origin/$SOURCE_BRANCH"
        SOURCE_LABEL="origin/$SOURCE_BRANCH (plus récent de $behind commit(s) que ton local)"
    elif [ "$ahead" -gt 0 ] && [ "$behind" -eq 0 ]; then
        SOURCE_REF="refs/heads/$SOURCE_BRANCH"
        SOURCE_LABEL="$SOURCE_BRANCH (local, $ahead commit(s) d'avance sur origin)"
    elif [ "$ahead" -gt 0 ] && [ "$behind" -gt 0 ]; then
        echo ""
        printf "${YELLOW}ATTENTION : '%s' local et 'origin/%s' ont divergé !${RESET}\n" "$SOURCE_BRANCH" "$SOURCE_BRANCH"
        printf "  [1] Local   (%s)        : %s\n" "$SOURCE_BRANCH" "$(get_commit_summary "refs/heads/$SOURCE_BRANCH")"
        printf "  [2] Distant (origin/%s) : %s\n" "$SOURCE_BRANCH" "$(get_commit_summary "refs/remotes/origin/$SOURCE_BRANCH")"
        pick=""
        while [ "$pick" != "1" ] && [ "$pick" != "2" ]; do
            read -r -p "Quelle version de '$SOURCE_BRANCH' veux-tu copier ? (1 ou 2) : " pick
        done
        if [ "$pick" = "1" ]; then
            SOURCE_REF="refs/heads/$SOURCE_BRANCH"
            SOURCE_LABEL="$SOURCE_BRANCH (local)"
        else
            SOURCE_REF="refs/remotes/origin/$SOURCE_BRANCH"
            SOURCE_LABEL="origin/$SOURCE_BRANCH (distant)"
        fi
    else
        SOURCE_REF="refs/heads/$SOURCE_BRANCH"
        SOURCE_LABEL="$SOURCE_BRANCH"
    fi
elif [ "$SRC_LOCAL" -eq 1 ]; then
    SOURCE_REF="refs/heads/$SOURCE_BRANCH"
    SOURCE_LABEL="$SOURCE_BRANCH (local)"
else
    SOURCE_REF="refs/remotes/origin/$SOURCE_BRANCH"
    SOURCE_LABEL="origin/$SOURCE_BRANCH (distant)"
fi

# 7. Protection contre la perte de modifications non commitées
IS_TARGET_CURRENT=0
if [ "$TARGET_BRANCH" = "$CURRENT_BRANCH" ]; then
    IS_TARGET_CURRENT=1
fi

if [ "$IS_TARGET_CURRENT" -eq 1 ] && [ -n "$TRACKED_DIRTY" ]; then
    echo ""
    printf "${RED}ERREUR : Tu as des modifications non commitées sur ta branche actuelle '%s'.${RESET}\n" "$CURRENT_BRANCH"
    printf "${RED}Remplacer '%s' effacerait définitivement ces modifications.${RESET}\n" "$TARGET_BRANCH"
    printf "${YELLOW}Fais d'abord un commit (git add / git commit) ou un git stash, puis relance ce script.${RESET}\n"
    pause_exit 1
fi

# 8. Afficher le récapitulatif et demander confirmation
TARGET_IN_LOCAL=0
TARGET_IN_REMOTE=0
[ -n "${LOCAL_MAP[$TARGET_BRANCH]+x}" ] && TARGET_IN_LOCAL=1
[ -n "${REMOTE_MAP[$TARGET_BRANCH]+x}" ] && TARGET_IN_REMOTE=1

TARGET_LOCAL_HASH=""
TARGET_REMOTE_HASH=""
[ "$TARGET_IN_LOCAL" -eq 1 ] && TARGET_LOCAL_HASH="$(git rev-parse "refs/heads/$TARGET_BRANCH" 2>/dev/null || true)"
[ "$TARGET_IN_REMOTE" -eq 1 ] && TARGET_REMOTE_HASH="$(git rev-parse "refs/remotes/origin/$TARGET_BRANCH" 2>/dev/null || true)"

SOURCE_SUMMARY="$(get_commit_summary "$SOURCE_REF")"
REFSPEC="refs/heads/${TARGET_BRANCH}:refs/heads/${TARGET_BRANCH}"

echo ""
printf "${YELLOW}==============================================================${RESET}\n"
printf "${YELLOW}  RECAPITULATIF DE L'OPERATION${RESET}\n"
printf "${YELLOW}==============================================================${RESET}\n"
printf "  Branche REMPLACEE (cible) : ${RED}%s${RESET}\n" "$TARGET_BRANCH"
if [ "$TARGET_IN_LOCAL" -eq 1 ] && [ "$TARGET_IN_REMOTE" -eq 1 ] && [ "$TARGET_LOCAL_HASH" != "$TARGET_REMOTE_HASH" ]; then
    printf "    ${GRAY}État actuel (local)     : %s${RESET}\n" "$(get_commit_summary "refs/heads/$TARGET_BRANCH")"
    printf "    ${YELLOW}État actuel (origin)    : %s${RESET}\n\n" "$(get_commit_summary "refs/remotes/origin/$TARGET_BRANCH")"
elif [ "$TARGET_IN_LOCAL" -eq 1 ]; then
    printf "    ${GRAY}État actuel             : %s${RESET}\n\n" "$(get_commit_summary "refs/heads/$TARGET_BRANCH")"
else
    printf "    ${GRAY}État actuel (origin)    : %s${RESET}\n\n" "$(get_commit_summary "refs/remotes/origin/$TARGET_BRANCH")"
fi
printf "  Remplacée PAR (source)    : ${GREEN}%s${RESET}\n" "$SOURCE_LABEL"
printf "    ${GRAY}Nouvel état             : %s${RESET}\n\n" "$SOURCE_SUMMARY"
printf "  ${WHITE}Commandes qui vont être exécutées :${RESET}\n"
if [ "$IS_TARGET_CURRENT" -eq 1 ]; then
    printf "    ${CYAN}1. git reset --hard %s${RESET}\n" "$SOURCE_REF"
else
    printf "    ${CYAN}1. git branch -f %s %s${RESET}\n" "$TARGET_BRANCH" "$SOURCE_REF"
fi
if [ "$HAS_ORIGIN" -eq 1 ]; then
    printf "    ${CYAN}2. git push -u --force-with-lease origin %s${RESET}\n" "$REFSPEC"
fi
printf "${YELLOW}==============================================================${RESET}\n"

if [ -n "$ALL_DIRTY" ] && [ "$IS_TARGET_CURRENT" -eq 0 ]; then
    printf "${YELLOW}RAPPEL : tes modifications non commitées ne seront PAS incluses dans cette copie.${RESET}\n"
fi

read -r -p "Confirmer le remplacement de '$TARGET_BRANCH' par '$SOURCE_BRANCH' ? (o/N) : " confirm
if ! is_yes "$confirm"; then
    printf "${YELLOW}Opération annulée. Aucune modification n'a été effectuée.${RESET}\n"
    pause_exit 0
fi

# 9. Exécution des commandes Git
echo ""
if [ "$IS_TARGET_CURRENT" -eq 1 ]; then
    printf "${CYAN}>> git reset --hard %s${RESET}\n" "$SOURCE_REF"
    if ! git reset --hard "$SOURCE_REF"; then
        printf "${RED}ERREUR lors du git reset --hard.${RESET}\n"
        pause_exit 1
    fi
else
    printf "${CYAN}>> git branch -f %s %s${RESET}\n" "$TARGET_BRANCH" "$SOURCE_REF"
    if ! git branch -f "$TARGET_BRANCH" "$SOURCE_REF"; then
        printf "${RED}ERREUR lors de la mise à jour locale de la branche '%s'.${RESET}\n" "$TARGET_BRANCH"
        pause_exit 1
    fi
fi

if [ "$HAS_ORIGIN" -eq 1 ]; then
    echo ""
    printf "${CYAN}>> git push -u --force-with-lease origin %s${RESET}\n" "$REFSPEC"
    if ! git push -u --force-with-lease origin "$REFSPEC"; then
        echo ""
        printf "${YELLOW}Le push sécurisé (--force-with-lease) a été refusé par GitHub.${RESET}\n"
        read -r -p "Veux-tu forcer le push sur GitHub avec --force ? (o/N) : " force_confirm
        if is_yes "$force_confirm"; then
            printf "${CYAN}>> git push -u --force origin %s${RESET}\n" "$REFSPEC"
            if ! git push -u --force origin "$REFSPEC"; then
                printf "${RED}ERREUR lors du git push --force.${RESET}\n"
                pause_exit 1
            fi
        else
            printf "${YELLOW}Push annulé. Attention : la branche locale '%s' a été mise à jour mais pas GitHub.${RESET}\n" "$TARGET_BRANCH"
            pause_exit 1
        fi
    fi
fi

echo ""
printf "${GREEN}==============================================================${RESET}\n"
printf "${GREEN}  SUCCES : '%s' est maintenant identique à '%s' !${RESET}\n" "$TARGET_BRANCH" "$SOURCE_BRANCH"
printf "${GREEN}  Nouveau commit : %s${RESET}\n" "$(get_commit_summary "refs/heads/$TARGET_BRANCH")"
printf "${GREEN}==============================================================${RESET}\n"

if [ "$IS_TARGET_CURRENT" -eq 0 ] && [ -n "$CURRENT_BRANCH" ]; then
    echo ""
    printf "${CYAN}Tu es toujours sur ta branche actuelle : %s${RESET}\n" "$CURRENT_BRANCH"
    read -r -p "Veux-tu basculer sur '$TARGET_BRANCH' maintenant ? (o/N) : " switch_branch
    if is_yes "$switch_branch"; then
        printf "${CYAN}>> git checkout %s${RESET}\n" "$TARGET_BRANCH"
        git checkout "$TARGET_BRANCH"
    fi
fi

pause_exit 0
