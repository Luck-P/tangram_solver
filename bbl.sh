#!/usr/bin/env bash
# Script interactif pour fusionner proprement une branche Git dans une autre (Arch Linux / Linux)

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

return_to_orig_branch() {
    local orig="$1"
    local cur_target="$2"
    if [ -n "$orig" ] && [ "$orig" != "$cur_target" ]; then
        printf "${CYAN}>> git checkout %s${RESET}\n" "$orig"
        git checkout "$orig"
    fi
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
printf "${CYAN}  FUSION / COPIE PROPRE DE BRANCHE GIT - %s (Linux)${RESET}\n" "$REPO_NAME"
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

if [ -n "$TRACKED_DIRTY" ]; then
    echo ""
    printf "${RED}ERREUR : Tu as des modifications locales non commitées :${RESET}\n"
    git -c core.quotepath=false status --short
    echo ""
    printf "${YELLOW}Pour faire un merge propre sans risque, fais d'abord un commit (git add / git commit) ou un git stash, puis relance ce script.${RESET}\n"
    pause_exit 1
fi

if [ -n "$ALL_DIRTY" ]; then
    echo ""
    printf "${YELLOW}Note : Tu as des fichiers non suivis (untracked) dans le dossier :${RESET}\n"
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
    printf "${RED}ERREUR : Il faut au moins 2 branches dans le dépôt pour effectuer une fusion.${RESET}\n"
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
printf "${GRAY}Exemple : pour récupérer le travail de 'main' sur ta branche 'luck',${RESET}\n"
printf "${GRAY}  -> Branche CIBLE (mise à jour) : luck${RESET}\n"
printf "${GRAY}  -> Branche SOURCE (à merger)   : main${RESET}\n"
printf "${GRAY}Exemple : pour envoyer ton travail de 'luck' sur 'main',${RESET}\n"
printf "${GRAY}  -> Branche CIBLE (mise à jour) : main${RESET}\n"
printf "${GRAY}  -> Branche SOURCE (à merger)   : luck${RESET}\n"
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

# 5. Demander la branche cible (à mettre à jour) et la branche source (à fusionner dedans)
if ! resolve_branch_selection "1. Quelle branche veux-tu METTRE A JOUR (branche CIBLE qui reçoit le merge) ? [numéro/nom ou 'q']"; then
    printf "${YELLOW}Opération annulée.${RESET}\n"
    pause_exit 0
fi
TARGET_BRANCH="$SELECTED_BRANCH"

if ! resolve_branch_selection "2. Depuis quelle branche veux-tu copier / fusionner dans '$TARGET_BRANCH' (branche SOURCE) ? [numéro/nom ou 'q']" "$TARGET_BRANCH"; then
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
            read -r -p "Quelle version de '$SOURCE_BRANCH' veux-tu fusionner ? (1 ou 2) : " pick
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

# 7. Analyser l'état de la branche CIBLE (local vs origin)
TARGET_IN_LOCAL=0
TARGET_IN_REMOTE=0
[ -n "${LOCAL_MAP[$TARGET_BRANCH]+x}" ] && TARGET_IN_LOCAL=1
[ -n "${REMOTE_MAP[$TARGET_BRANCH]+x}" ] && TARGET_IN_REMOTE=1

IS_TARGET_CURRENT=0
[ "$TARGET_BRANCH" = "$CURRENT_BRANCH" ] && IS_TARGET_CURRENT=1

TARGET_SYNC_MODE="none" # none | ff | merge
TARGET_LOCAL_HASH=""
TARGET_REMOTE_HASH=""
[ "$TARGET_IN_LOCAL" -eq 1 ] && TARGET_LOCAL_HASH="$(git rev-parse "refs/heads/$TARGET_BRANCH" 2>/dev/null || true)"
[ "$TARGET_IN_REMOTE" -eq 1 ] && TARGET_REMOTE_HASH="$(git rev-parse "refs/remotes/origin/$TARGET_BRANCH" 2>/dev/null || true)"

if [ "$TARGET_IN_LOCAL" -eq 1 ] && [ "$TARGET_IN_REMOTE" -eq 1 ] && [ "$TARGET_LOCAL_HASH" != "$TARGET_REMOTE_HASH" ]; then
    t_counts="$(git rev-list --left-right --count "refs/heads/$TARGET_BRANCH...refs/remotes/origin/$TARGET_BRANCH" 2>/dev/null || echo "0 0")"
    read -r t_ahead t_behind <<< "$t_counts"
    t_ahead="${t_ahead:-0}"
    t_behind="${t_behind:-0}"

    if [ "$t_ahead" -eq 0 ] && [ "$t_behind" -gt 0 ]; then
        TARGET_SYNC_MODE="ff"
    elif [ "$t_behind" -gt 0 ]; then
        TARGET_SYNC_MODE="merge"
    fi
fi

# 8. Afficher le récapitulatif et demander confirmation
SOURCE_SUMMARY="$(get_commit_summary "$SOURCE_REF")"
REFSPEC="refs/heads/${TARGET_BRANCH}:refs/heads/${TARGET_BRANCH}"

echo ""
printf "${YELLOW}==============================================================${RESET}\n"
printf "${YELLOW}  RECAPITULATIF DE LA FUSION (MERGE PROPRE)${RESET}\n"
printf "${YELLOW}==============================================================${RESET}\n"
printf "  Branche CIBLE (mise à jour) : ${CYAN}%s${RESET}\n" "$TARGET_BRANCH"
if [ "$TARGET_IN_LOCAL" -eq 1 ] && [ "$TARGET_IN_REMOTE" -eq 1 ] && [ "$TARGET_LOCAL_HASH" != "$TARGET_REMOTE_HASH" ]; then
    printf "    ${GRAY}État actuel (local)       : %s${RESET}\n" "$(get_commit_summary "refs/heads/$TARGET_BRANCH")"
    printf "    ${YELLOW}État actuel (origin)      : %s${RESET}\n\n" "$(get_commit_summary "refs/remotes/origin/$TARGET_BRANCH")"
elif [ "$TARGET_IN_LOCAL" -eq 1 ]; then
    printf "    ${GRAY}État actuel               : %s${RESET}\n\n" "$(get_commit_summary "refs/heads/$TARGET_BRANCH")"
else
    printf "    ${GRAY}État actuel (origin)      : %s${RESET}\n\n" "$(get_commit_summary "refs/remotes/origin/$TARGET_BRANCH")"
fi
printf "  Branche SOURCE (à fusionner): ${GREEN}%s${RESET}\n" "$SOURCE_LABEL"
printf "    ${GRAY}Dernier commit            : %s${RESET}\n\n" "$SOURCE_SUMMARY"
printf "  ${WHITE}Commandes qui vont être exécutées :${RESET}\n"
STEP_NUM=1
if [ "$TARGET_IN_LOCAL" -eq 0 ]; then
    printf "    ${CYAN}%d. git checkout -b %s refs/remotes/origin/%s${RESET}\n" "$STEP_NUM" "$TARGET_BRANCH" "$TARGET_BRANCH"
    STEP_NUM=$((STEP_NUM + 1))
elif [ "$IS_TARGET_CURRENT" -eq 0 ]; then
    printf "    ${CYAN}%d. git checkout %s${RESET}\n" "$STEP_NUM" "$TARGET_BRANCH"
    STEP_NUM=$((STEP_NUM + 1))
fi
if [ "$TARGET_SYNC_MODE" = "ff" ]; then
    printf "    ${CYAN}%d. git merge --ff-only refs/remotes/origin/%s  (mise à jour depuis origin)${RESET}\n" "$STEP_NUM" "$TARGET_BRANCH"
    STEP_NUM=$((STEP_NUM + 1))
elif [ "$TARGET_SYNC_MODE" = "merge" ]; then
    printf "    ${CYAN}%d. git merge refs/remotes/origin/%s --no-edit  (synchronisation avec origin)${RESET}\n" "$STEP_NUM" "$TARGET_BRANCH"
    STEP_NUM=$((STEP_NUM + 1))
fi
printf "    ${CYAN}%d. git merge %s --no-edit${RESET}\n" "$STEP_NUM" "$SOURCE_REF"
STEP_NUM=$((STEP_NUM + 1))
if [ "$HAS_ORIGIN" -eq 1 ]; then
    printf "    ${CYAN}%d. git push -u origin %s${RESET}\n" "$STEP_NUM" "$REFSPEC"
fi
printf "${YELLOW}==============================================================${RESET}\n"

read -r -p "Confirmer la fusion propre de '$SOURCE_BRANCH' dans '$TARGET_BRANCH' ? (o/N) : " confirm
if ! is_yes "$confirm"; then
    printf "${YELLOW}Opération annulée. Aucune modification n'a été effectuée.${RESET}\n"
    pause_exit 0
fi

# 9. Exécution des commandes Git (merge propre, sans force push)
echo ""
if [ "$TARGET_IN_LOCAL" -eq 0 ]; then
    printf "${CYAN}>> git checkout -b %s refs/remotes/origin/%s${RESET}\n" "$TARGET_BRANCH" "$TARGET_BRANCH"
    if ! git checkout -b "$TARGET_BRANCH" "refs/remotes/origin/$TARGET_BRANCH"; then
        printf "${RED}ERREUR lors de la création/bascule sur '%s'.${RESET}\n" "$TARGET_BRANCH"
        pause_exit 1
    fi
elif [ "$IS_TARGET_CURRENT" -eq 0 ]; then
    printf "${CYAN}>> git checkout %s${RESET}\n" "$TARGET_BRANCH"
    if ! git checkout "$TARGET_BRANCH"; then
        printf "${RED}ERREUR lors de la bascule sur '%s'.${RESET}\n" "$TARGET_BRANCH"
        pause_exit 1
    fi
fi

if [ "$TARGET_SYNC_MODE" = "ff" ]; then
    echo ""
    printf "${CYAN}>> git merge --ff-only refs/remotes/origin/%s${RESET}\n" "$TARGET_BRANCH"
    if ! git merge --ff-only "refs/remotes/origin/$TARGET_BRANCH"; then
        printf "${RED}ERREUR lors de la mise à jour de '%s' depuis origin.${RESET}\n" "$TARGET_BRANCH"
        return_to_orig_branch "$CURRENT_BRANCH" "$TARGET_BRANCH"
        pause_exit 1
    fi
elif [ "$TARGET_SYNC_MODE" = "merge" ]; then
    echo ""
    printf "${CYAN}>> git merge refs/remotes/origin/%s --no-edit${RESET}\n" "$TARGET_BRANCH"
    if ! git merge "refs/remotes/origin/$TARGET_BRANCH" --no-edit; then
        echo ""
        printf "${RED}CONFLIT détecté entre ton '%s' local et 'origin/%s' !${RESET}\n" "$TARGET_BRANCH" "$TARGET_BRANCH"
        printf "${YELLOW}Annulation du merge par sécurité (git merge --abort)...${RESET}\n"
        git merge --abort 2>/dev/null || true
        return_to_orig_branch "$CURRENT_BRANCH" "$TARGET_BRANCH"
        printf "${YELLOW}Résous d'abord la divergence entre '%s' et 'origin/%s', puis relance le script.${RESET}\n" "$TARGET_BRANCH" "$TARGET_BRANCH"
        pause_exit 1
    fi
fi

echo ""
printf "${CYAN}>> git merge %s --no-edit${RESET}\n" "$SOURCE_REF"
if ! git merge "$SOURCE_REF" --no-edit; then
    echo ""
    printf "${RED}==============================================================${RESET}\n"
    printf "${RED}  CONFLIT DE MERGE DETECTE !${RESET}\n"
    printf "${RED}==============================================================${RESET}\n"
    printf "${YELLOW}Fichiers en conflit :${RESET}\n"
    git -c core.quotepath=false diff --name-only --diff-filter=U
    echo ""
    printf "${WHITE}Que veux-tu faire ?${RESET}\n"
    printf "  ${CYAN}[1] Annuler le merge proprement (git merge --abort) et ne rien modifier${RESET}\n"
    printf "  ${YELLOW}[2] Résoudre automatiquement les conflits en gardant la version de '%s' (git merge -X theirs)${RESET}\n" "$SOURCE_BRANCH"
    printf "  ${GRAY}[3] Laisser les conflits ouverts pour les résoudre à la main (dans VS Code, etc.)${RESET}\n"

    conflict_choice=""
    while [ "$conflict_choice" != "1" ] && [ "$conflict_choice" != "2" ] && [ "$conflict_choice" != "3" ]; do
        read -r -p "Ton choix (1, 2 ou 3) [défaut: 1] : " conflict_choice
        conflict_choice="${conflict_choice:-1}"
    done

    if [ "$conflict_choice" = "1" ]; then
        printf "${CYAN}>> git merge --abort${RESET}\n"
        git merge --abort
        return_to_orig_branch "$CURRENT_BRANCH" "$TARGET_BRANCH"
        printf "${YELLOW}Merge annulé proprement. Aucune modification appliquée.${RESET}\n"
        pause_exit 0
    elif [ "$conflict_choice" = "2" ]; then
        printf "${CYAN}>> git merge --abort${RESET}\n"
        git merge --abort
        printf "${CYAN}>> git merge -X theirs %s --no-edit${RESET}\n" "$SOURCE_REF"
        if ! git merge -X theirs "$SOURCE_REF" --no-edit; then
            echo ""
            printf "${RED}ERREUR : Même avec '-X theirs', certains conflits (ex. fichier supprimé vs modifié) nécessitent une résolution manuelle.${RESET}\n"
            printf "${YELLOW}Annulation propre (git merge --abort)...${RESET}\n"
            git merge --abort 2>/dev/null || true
            return_to_orig_branch "$CURRENT_BRANCH" "$TARGET_BRANCH"
            pause_exit 1
        fi
    else
        echo ""
        printf "${YELLOW}Tu es actuellement sur la branche '%s' avec les conflits prêts à être résolus.${RESET}\n" "$TARGET_BRANCH"
        printf "${WHITE}Une fois les fichiers corrigés, exécute :${RESET}\n"
        printf "  ${CYAN}git add .${RESET}\n"
        printf "  ${CYAN}git commit${RESET}\n"
        if [ "$HAS_ORIGIN" -eq 1 ]; then
            printf "  ${CYAN}git push origin %s${RESET}\n" "$TARGET_BRANCH"
        fi
        pause_exit 1
    fi
fi

if [ "$HAS_ORIGIN" -eq 1 ]; then
    echo ""
    printf "${CYAN}>> git push -u origin %s${RESET}\n" "$REFSPEC"
    if ! git push -u origin "$REFSPEC"; then
        echo ""
        printf "${RED}ERREUR lors du push sur GitHub (origin).${RESET}\n"
        printf "${YELLOW}Quelqu'un a peut-être poussé sur '%s' entre-temps. Relance ce script pour re-synchroniser proprement.${RESET}\n" "$TARGET_BRANCH"
        pause_exit 1
    fi
fi

echo ""
printf "${GREEN}==============================================================${RESET}\n"
printf "${GREEN}  SUCCES : '%s' a été fusionnée proprement dans '%s' !${RESET}\n" "$SOURCE_BRANCH" "$TARGET_BRANCH"
printf "${GREEN}  Dernier commit sur '%s' : %s${RESET}\n" "$TARGET_BRANCH" "$(get_commit_summary "refs/heads/$TARGET_BRANCH")"
printf "${GREEN}==============================================================${RESET}\n"

if [ "$IS_TARGET_CURRENT" -eq 0 ] && [ -n "$CURRENT_BRANCH" ]; then
    echo ""
    if [ "$TARGET_BRANCH" = "main" ]; then
        printf "${CYAN}Retour automatique sur ta branche de travail '%s' (pour éviter de coder sur 'main')...${RESET}\n" "$CURRENT_BRANCH"
        git checkout "$CURRENT_BRANCH"
    else
        printf "${CYAN}Tu es actuellement sur la branche : %s${RESET}\n" "$TARGET_BRANCH"
        read -r -p "Veux-tu retourner sur ta branche précédente '$CURRENT_BRANCH' ? (o/N) : " go_back
        if is_yes "$go_back"; then
            printf "${CYAN}>> git checkout %s${RESET}\n" "$CURRENT_BRANCH"
            git checkout "$CURRENT_BRANCH"
        fi
    fi
fi

pause_exit 0
