<# :
@echo off
chcp 65001 >nul
set "SYNC_SCRIPT_PATH=%~f0"
powershell -NoProfile -ExecutionPolicy Bypass -Command "Invoke-Expression ([System.IO.File]::ReadAllText($env:SYNC_SCRIPT_PATH, [System.Text.Encoding]::UTF8))"
exit /b %ERRORLEVEL%
#>

$ErrorActionPreference = 'Continue'
[Console]::OutputEncoding = [System.Text.Encoding]::UTF8
[Console]::InputEncoding  = [System.Text.Encoding]::UTF8
$OutputEncoding = [System.Text.Encoding]::UTF8

function Pause-Exit {
    param([int]$Code = 0)
    Write-Host ""
    try {
        [void](Read-Host "Appuie sur Entrée pour fermer")
    } catch {
        # Ignore when stdin is redirected
    }
    exit $Code
}

function Get-CommitSummary {
    param([string]$Ref)
    $info = git -c core.quotepath=false log -1 --format="%h | %s (%cr)" $Ref 2>$null
    if ($LASTEXITCODE -eq 0 -and $info) {
        return ($info | Select-Object -First 1)
    }
    return "(inconnu)"
}

function Return-ToOrigBranch {
    param([string]$OrigBranch, [string]$CurrentTarget)
    if ($OrigBranch -and ($OrigBranch -cne $CurrentTarget)) {
        Write-Host ">> git checkout $OrigBranch" -ForegroundColor Cyan
        git checkout $OrigBranch
    }
}

function Resolve-BranchSelection {
    param(
        [string]$Prompt,
        [System.Collections.Generic.List[string]]$Branches,
        [string]$ForbiddenBranch = ""
    )

    while ($true) {
        $raw = Read-Host $Prompt
        if ($null -eq $raw) {
            return $null
        }
        $inputVal = $raw.Trim()
        if ($inputVal -eq "") {
            Write-Host "  Merci d'entrer un numéro ou un nom de branche." -ForegroundColor Yellow
            continue
        }
        if ($inputVal -ieq "q" -or $inputVal -ieq "quit" -or $inputVal -ieq "quitter") {
            return $null
        }

        $chosen = $null
        $idx = 0
        if ([int]::TryParse($inputVal, [ref]$idx)) {
            if ($idx -ge 1 -and $idx -le $Branches.Count) {
                $chosen = $Branches[$idx - 1]
            } else {
                Write-Host "  Numéro invalide. Choisis un nombre entre 1 et $($Branches.Count)." -ForegroundColor Red
                continue
            }
        } else {
            # Correspondance exacte d'abord
            foreach ($b in $Branches) {
                if ([string]::Equals($b, $inputVal, [System.StringComparison]::Ordinal)) {
                    $chosen = $b
                    break
                }
            }
            # Sinon correspondance insensible à la casse
            if (-not $chosen) {
                foreach ($b in $Branches) {
                    if ([string]::Equals($b, $inputVal, [System.StringComparison]::OrdinalIgnoreCase)) {
                        $chosen = $b
                        break
                    }
                }
            }
            if (-not $chosen) {
                Write-Host "  Branche '$inputVal' introuvable. Choisis un numéro ou un nom dans la liste ci-dessus." -ForegroundColor Red
                continue
            }
        }

        if ($ForbiddenBranch -ne "" -and [string]::Equals($chosen, $ForbiddenBranch, [System.StringComparison]::Ordinal)) {
            Write-Host "  La branche source et la branche cible ne peuvent pas être identiques ('$chosen')." -ForegroundColor Red
            continue
        }

        return $chosen
    }
}

try {
    $scriptDir = Split-Path -Parent $env:SYNC_SCRIPT_PATH
    Set-Location $scriptDir

    # Vérifier que git est installé
    $gitCmd = Get-Command git -ErrorAction SilentlyContinue
    if (-not $gitCmd) {
        Write-Host "ERREUR : Git n'est pas installé ou n'est pas dans le PATH." -ForegroundColor Red
        Pause-Exit 1
    }

    # Vérifier qu'on est dans un dépôt Git
    $repoRoot = git rev-parse --show-toplevel 2>$null
    if ($LASTEXITCODE -ne 0 -or -not $repoRoot) {
        Write-Host "ERREUR : Ce script doit se trouver dans un dépôt Git." -ForegroundColor Red
        Pause-Exit 1
    }
    Set-Location $repoRoot
    $repoName = Split-Path -Leaf $repoRoot

    Write-Host "==============================================================" -ForegroundColor Cyan
    Write-Host "  FUSION / COPIE PROPRE DE BRANCHE GIT - $repoName (Windows)" -ForegroundColor Cyan
    Write-Host "==============================================================" -ForegroundColor Cyan
    Write-Host ""

    # 1. Fetch depuis origin
    $hasOrigin = $false
    $originUrl = git remote get-url origin 2>$null
    if ($LASTEXITCODE -eq 0 -and $originUrl) {
        $hasOrigin = $true
        Write-Host "Synchronisation avec le dépôt distant (git fetch --all --prune)..." -ForegroundColor DarkGray
        git fetch --all --prune
        if ($LASTEXITCODE -ne 0) {
            Write-Host ""
            Write-Host "ATTENTION : Impossible de contacter GitHub (origin)." -ForegroundColor Yellow
            $cont = Read-Host "Veux-tu continuer uniquement en local sans push ? (o/N)"
            if ($cont -notmatch '^(o|oui|y|yes)$') {
                Write-Host "Opération annulée." -ForegroundColor Yellow
                Pause-Exit 1
            }
            $hasOrigin = $false
        }
        Write-Host ""
    }

    # 2. Détecter la branche actuelle
    $currentBranch = git symbolic-ref --short HEAD 2>$null
    if ($LASTEXITCODE -ne 0 -or -not $currentBranch) {
        $currentBranch = ""
        Write-Host "Branche actuelle : (HEAD détaché)" -ForegroundColor Yellow
    } else {
        Write-Host "Branche actuelle : " -NoNewline
        Write-Host $currentBranch -ForegroundColor Green
    }

    # 3. Vérifier l'état du répertoire de travail
    $trackedDirty = @(git -c core.quotepath=false status --porcelain --untracked-files=no 2>$null | Where-Object { $_ -ne "" })
    $allDirty     = @(git -c core.quotepath=false status --porcelain 2>$null | Where-Object { $_ -ne "" })

    if ($trackedDirty.Count -gt 0) {
        Write-Host ""
        Write-Host "ERREUR : Tu as des modifications locales non commitées :" -ForegroundColor Red
        git -c core.quotepath=false status --short
        Write-Host ""
        Write-Host "Pour faire un merge propre sans risque, fais d'abord un commit (git add / git commit) ou un git stash, puis relance ce script." -ForegroundColor Yellow
        Pause-Exit 1
    }

    if ($allDirty.Count -gt 0) {
        Write-Host ""
        Write-Host "Note : Tu as des fichiers non suivis (untracked) dans le dossier :" -ForegroundColor Yellow
        git -c core.quotepath=false status --short
    }

    # 4. Récupérer toutes les branches (locales + origin)
    $localSet  = New-Object 'System.Collections.Generic.HashSet[string]' ([System.StringComparer]::Ordinal)
    $remoteSet = New-Object 'System.Collections.Generic.HashSet[string]' ([System.StringComparer]::Ordinal)
    $branches  = New-Object 'System.Collections.Generic.List[string]'

    $localRefs = @(git for-each-ref --format="%(refname)" refs/heads 2>$null)
    foreach ($ref in $localRefs) {
        if ($ref -and $ref.StartsWith("refs/heads/")) {
            $name = $ref.Substring("refs/heads/".Length)
            if ($localSet.Add($name)) {
                $branches.Add($name)
            }
        }
    }

    $remoteRefs = @(git for-each-ref --format="%(refname)" refs/remotes/origin 2>$null)
    foreach ($ref in $remoteRefs) {
        if ($ref -and $ref.StartsWith("refs/remotes/origin/")) {
            $name = $ref.Substring("refs/remotes/origin/".Length)
            if ($name -eq "HEAD") { continue }
            [void]$remoteSet.Add($name)
            if (-not $localSet.Contains($name)) {
                $branches.Add($name)
            }
        }
    }

    if ($branches.Count -lt 2) {
        Write-Host ""
        Write-Host "ERREUR : Il faut au moins 2 branches dans le dépôt pour effectuer une fusion." -ForegroundColor Red
        Pause-Exit 1
    }

    # Afficher la liste des branches avec leur état
    Write-Host ""
    Write-Host "Branches disponibles :" -ForegroundColor White
    for ($i = 0; $i -lt $branches.Count; $i++) {
        $b = $branches[$i]
        $inLocal  = $localSet.Contains($b)
        $inRemote = $remoteSet.Contains($b)
        $tag = ""
        if ($b -ceq $currentBranch) {
            $tag = " (actuelle)"
        }

        $displayRef = ""
        $syncNote = ""
        if ($inLocal -and $inRemote) {
            $countsRaw = git rev-list --left-right --count "refs/heads/$b...refs/remotes/origin/$b" 2>$null
            $parts = @()
            if ($countsRaw) { $parts = ($countsRaw.Trim() -split '\s+') }
            $ahead  = if ($parts.Count -ge 2) { [int]$parts[0] } else { 0 }
            $behind = if ($parts.Count -ge 2) { [int]$parts[1] } else { 0 }

            if ($ahead -eq 0 -and $behind -gt 0) {
                $displayRef = "refs/remotes/origin/$b"
                $syncNote = " [origin/$b : +$behind commit(s) vs local]"
            } elseif ($ahead -gt 0 -and $behind -eq 0) {
                $displayRef = "refs/heads/$b"
                $syncNote = " [local : +$ahead commit(s) non pushés]"
            } elseif ($ahead -gt 0 -and $behind -gt 0) {
                $displayRef = "refs/heads/$b"
                $syncNote = " [divergé : local +$ahead / origin +$behind]"
            } else {
                $displayRef = "refs/heads/$b"
            }
        } elseif ($inLocal) {
            $displayRef = "refs/heads/$b"
            $syncNote = " [local uniquement]"
        } else {
            $displayRef = "refs/remotes/origin/$b"
            $syncNote = " [distant origin uniquement]"
        }

        $summary = Get-CommitSummary $displayRef
        $num = $i + 1
        Write-Host ("  [{0}] " -f $num) -ForegroundColor Cyan -NoNewline
        Write-Host ("{0}{1}" -f $b, $tag) -ForegroundColor White -NoNewline
        Write-Host (" - {0}" -f $summary) -ForegroundColor DarkGray -NoNewline
        if ($syncNote) {
            Write-Host $syncNote -ForegroundColor Yellow
        } else {
            Write-Host ""
        }
    }

    Write-Host ""
    Write-Host "--------------------------------------------------------------" -ForegroundColor DarkGray
    Write-Host "Exemple : pour récupérer le travail de 'main' sur ta branche 'elie'," -ForegroundColor DarkGray
    Write-Host "  -> Branche CIBLE (mise à jour) : elie" -ForegroundColor DarkGray
    Write-Host "  -> Branche SOURCE (à merger)   : main" -ForegroundColor DarkGray
    Write-Host "Exemple : pour envoyer ton travail de 'elie' sur 'main'," -ForegroundColor DarkGray
    Write-Host "  -> Branche CIBLE (mise à jour) : main" -ForegroundColor DarkGray
    Write-Host "  -> Branche SOURCE (à merger)   : elie" -ForegroundColor DarkGray
    Write-Host "--------------------------------------------------------------" -ForegroundColor DarkGray
    Write-Host ""

    # 5. Demander la branche cible (à mettre à jour) et la branche source (à fusionner dedans)
    $targetBranch = Resolve-BranchSelection `
        -Prompt "1. Quelle branche veux-tu METTRE A JOUR (branche CIBLE qui reçoit le merge) ? [numéro/nom ou 'q']" `
        -Branches $branches
    if (-not $targetBranch) {
        Write-Host "Opération annulée." -ForegroundColor Yellow
        Pause-Exit 0
    }

    $sourceBranch = Resolve-BranchSelection `
        -Prompt "2. Depuis quelle branche veux-tu copier / fusionner dans '$targetBranch' (branche SOURCE) ? [numéro/nom ou 'q']" `
        -Branches $branches `
        -ForbiddenBranch $targetBranch
    if (-not $sourceBranch) {
        Write-Host "Opération annulée." -ForegroundColor Yellow
        Pause-Exit 0
    }

    # 6. Déterminer la référence exacte pour la branche SOURCE
    $srcLocal  = $localSet.Contains($sourceBranch)
    $srcRemote = $remoteSet.Contains($sourceBranch)
    $sourceRef = ""
    $sourceLabel = ""

    if ($srcLocal -and $srcRemote) {
        $countsRaw = git rev-list --left-right --count "refs/heads/$sourceBranch...refs/remotes/origin/$sourceBranch" 2>$null
        $parts = @()
        if ($countsRaw) { $parts = ($countsRaw.Trim() -split '\s+') }
        $ahead  = if ($parts.Count -ge 2) { [int]$parts[0] } else { 0 }
        $behind = if ($parts.Count -ge 2) { [int]$parts[1] } else { 0 }

        if ($ahead -eq 0 -and $behind -gt 0) {
            $sourceRef = "refs/remotes/origin/$sourceBranch"
            $sourceLabel = "origin/$sourceBranch (plus récent de $behind commit(s) que ton local)"
        } elseif ($ahead -gt 0 -and $behind -eq 0) {
            $sourceRef = "refs/heads/$sourceBranch"
            $sourceLabel = "$sourceBranch (local, $ahead commit(s) d'avance sur origin)"
        } elseif ($ahead -gt 0 -and $behind -gt 0) {
            Write-Host ""
            Write-Host "ATTENTION : '$sourceBranch' local et 'origin/$sourceBranch' ont divergé !" -ForegroundColor Yellow
            Write-Host ("  [1] Local   ($sourceBranch)        : " + (Get-CommitSummary "refs/heads/$sourceBranch"))
            Write-Host ("  [2] Distant (origin/$sourceBranch) : " + (Get-CommitSummary "refs/remotes/origin/$sourceBranch"))
            $pick = ""
            while ($pick -ne "1" -and $pick -ne "2") {
                $pick = (Read-Host "Quelle version de '$sourceBranch' veux-tu fusionner ? (1 ou 2)").Trim()
            }
            if ($pick -eq "1") {
                $sourceRef = "refs/heads/$sourceBranch"
                $sourceLabel = "$sourceBranch (local)"
            } else {
                $sourceRef = "refs/remotes/origin/$sourceBranch"
                $sourceLabel = "origin/$sourceBranch (distant)"
            }
        } else {
            $sourceRef = "refs/heads/$sourceBranch"
            $sourceLabel = "$sourceBranch"
        }
    } elseif ($srcLocal) {
        $sourceRef = "refs/heads/$sourceBranch"
        $sourceLabel = "$sourceBranch (local)"
    } else {
        $sourceRef = "refs/remotes/origin/$sourceBranch"
        $sourceLabel = "origin/$sourceBranch (distant)"
    }

    # 7. Analyser l'état de la branche CIBLE (local vs origin)
    $targetInLocal  = $localSet.Contains($targetBranch)
    $targetInRemote = $remoteSet.Contains($targetBranch)
    $isTargetCurrent = ($targetBranch -ceq $currentBranch)

    $targetSyncMode = "none" # none | ff | merge
    $targetLocalHash  = if ($targetInLocal)  { (git rev-parse "refs/heads/$targetBranch" 2>$null) } else { "" }
    $targetRemoteHash = if ($targetInRemote) { (git rev-parse "refs/remotes/origin/$targetBranch" 2>$null) } else { "" }

    if ($targetInLocal -and $targetInRemote -and ($targetLocalHash -ne $targetRemoteHash)) {
        $tCountsRaw = git rev-list --left-right --count "refs/heads/$targetBranch...refs/remotes/origin/$targetBranch" 2>$null
        $tParts = @()
        if ($tCountsRaw) { $tParts = ($tCountsRaw.Trim() -split '\s+') }
        $tAhead  = if ($tParts.Count -ge 2) { [int]$tParts[0] } else { 0 }
        $tBehind = if ($tParts.Count -ge 2) { [int]$tParts[1] } else { 0 }

        if ($tAhead -eq 0 -and $tBehind -gt 0) {
            $targetSyncMode = "ff"
        } elseif ($tBehind -gt 0) {
            $targetSyncMode = "merge"
        }
    }

    # 8. Afficher le récapitulatif et demander confirmation
    $sourceSummary = Get-CommitSummary $sourceRef
    $refspec = "refs/heads/${targetBranch}:refs/heads/${targetBranch}"

    Write-Host ""
    Write-Host "==============================================================" -ForegroundColor Yellow
    Write-Host "  RECAPITULATIF DE LA FUSION (MERGE PROPRE)" -ForegroundColor Yellow
    Write-Host "==============================================================" -ForegroundColor Yellow
    Write-Host "  Branche CIBLE (mise à jour) : " -NoNewline
    Write-Host $targetBranch -ForegroundColor Cyan
    if ($targetInLocal -and $targetInRemote -and ($targetLocalHash -ne $targetRemoteHash)) {
        Write-Host "    État actuel (local)       : $(Get-CommitSummary "refs/heads/$targetBranch")" -ForegroundColor DarkGray
        Write-Host "    État actuel (origin)      : $(Get-CommitSummary "refs/remotes/origin/$targetBranch")" -ForegroundColor Yellow
    } elseif ($targetInLocal) {
        Write-Host "    État actuel               : $(Get-CommitSummary "refs/heads/$targetBranch")" -ForegroundColor DarkGray
    } else {
        Write-Host "    État actuel (origin)      : $(Get-CommitSummary "refs/remotes/origin/$targetBranch")" -ForegroundColor DarkGray
    }
    Write-Host ""
    Write-Host "  Branche SOURCE (à fusionner): " -NoNewline
    Write-Host $sourceLabel -ForegroundColor Green
    Write-Host "    Dernier commit            : $sourceSummary" -ForegroundColor DarkGray
    Write-Host ""
    Write-Host "  Commandes qui vont être exécutées :" -ForegroundColor White
    $stepNum = 1
    if (-not $targetInLocal) {
        Write-Host "    $stepNum. git checkout -b $targetBranch refs/remotes/origin/$targetBranch" -ForegroundColor Cyan
        $stepNum++
    } elseif (-not $isTargetCurrent) {
        Write-Host "    $stepNum. git checkout $targetBranch" -ForegroundColor Cyan
        $stepNum++
    }
    if ($targetSyncMode -eq "ff") {
        Write-Host "    $stepNum. git merge --ff-only refs/remotes/origin/$targetBranch  (mise à jour depuis origin)" -ForegroundColor Cyan
        $stepNum++
    } elseif ($targetSyncMode -eq "merge") {
        Write-Host "    $stepNum. git merge refs/remotes/origin/$targetBranch --no-edit  (synchronisation avec origin)" -ForegroundColor Cyan
        $stepNum++
    }
    Write-Host "    $stepNum. git merge $sourceRef --no-edit" -ForegroundColor Cyan
    $stepNum++
    if ($hasOrigin) {
        Write-Host "    $stepNum. git push -u origin $refspec" -ForegroundColor Cyan
    }
    Write-Host "==============================================================" -ForegroundColor Yellow

    $confirm = Read-Host "Confirmer la fusion propre de '$sourceBranch' dans '$targetBranch' ? (o/N)"
    if ($confirm -notmatch '^(o|oui|y|yes)$') {
        Write-Host "Opération annulée. Aucune modification n'a été effectuée." -ForegroundColor Yellow
        Pause-Exit 0
    }

    # 9. Exécution des commandes Git (merge propre, sans force push)
    Write-Host ""
    if (-not $targetInLocal) {
        Write-Host ">> git checkout -b $targetBranch refs/remotes/origin/$targetBranch" -ForegroundColor Cyan
        git checkout -b $targetBranch "refs/remotes/origin/$targetBranch"
        if ($LASTEXITCODE -ne 0) {
            Write-Host "ERREUR lors de la création/bascule sur '$targetBranch'." -ForegroundColor Red
            Pause-Exit 1
        }
    } elseif (-not $isTargetCurrent) {
        Write-Host ">> git checkout $targetBranch" -ForegroundColor Cyan
        git checkout $targetBranch
        if ($LASTEXITCODE -ne 0) {
            Write-Host "ERREUR lors de la bascule sur '$targetBranch'." -ForegroundColor Red
            Pause-Exit 1
        }
    }

    if ($targetSyncMode -eq "ff") {
        Write-Host ""
        Write-Host ">> git merge --ff-only refs/remotes/origin/$targetBranch" -ForegroundColor Cyan
        git merge --ff-only "refs/remotes/origin/$targetBranch"
        if ($LASTEXITCODE -ne 0) {
            Write-Host "ERREUR lors de la mise à jour de '$targetBranch' depuis origin." -ForegroundColor Red
            Return-ToOrigBranch $currentBranch $targetBranch
            Pause-Exit 1
        }
    } elseif ($targetSyncMode -eq "merge") {
        Write-Host ""
        Write-Host ">> git merge refs/remotes/origin/$targetBranch --no-edit" -ForegroundColor Cyan
        git merge "refs/remotes/origin/$targetBranch" --no-edit
        if ($LASTEXITCODE -ne 0) {
            Write-Host ""
            Write-Host "CONFLIT détecté entre ton '$targetBranch' local et 'origin/$targetBranch' !" -ForegroundColor Red
            Write-Host "Annulation du merge par sécurité (git merge --abort)..." -ForegroundColor Yellow
            git merge --abort 2>$null
            Return-ToOrigBranch $currentBranch $targetBranch
            Write-Host "Résous d'abord la divergence entre '$targetBranch' et 'origin/$targetBranch', puis relance le script." -ForegroundColor Yellow
            Pause-Exit 1
        }
    }

    Write-Host ""
    Write-Host ">> git merge $sourceRef --no-edit" -ForegroundColor Cyan
    git merge $sourceRef --no-edit
    if ($LASTEXITCODE -ne 0) {
        Write-Host ""
        Write-Host "==============================================================" -ForegroundColor Red
        Write-Host "  CONFLIT DE MERGE DETECTE !" -ForegroundColor Red
        Write-Host "==============================================================" -ForegroundColor Red
        Write-Host "Fichiers en conflit :" -ForegroundColor Yellow
        git -c core.quotepath=false diff --name-only --diff-filter=U
        Write-Host ""
        Write-Host "Que veux-tu faire ?" -ForegroundColor White
        Write-Host "  [1] Annuler le merge proprement (git merge --abort) et ne rien modifier" -ForegroundColor Cyan
        Write-Host "  [2] Résoudre automatiquement les conflits en gardant la version de '$sourceBranch' (git merge -X theirs)" -ForegroundColor Yellow
        Write-Host "  [3] Laisser les conflits ouverts pour les résoudre à la main (dans VS Code, etc.)" -ForegroundColor DarkGray

        $conflictChoice = ""
        while ($conflictChoice -ne "1" -and $conflictChoice -ne "2" -and $conflictChoice -ne "3") {
            $conflictChoice = (Read-Host "Ton choix (1, 2 ou 3) [défaut: 1]").Trim()
            if ($conflictChoice -eq "") { $conflictChoice = "1" }
        }

        if ($conflictChoice -eq "1") {
            Write-Host ">> git merge --abort" -ForegroundColor Cyan
            git merge --abort
            Return-ToOrigBranch $currentBranch $targetBranch
            Write-Host "Merge annulé proprement. Aucune modification appliquée." -ForegroundColor Yellow
            Pause-Exit 0
        } elseif ($conflictChoice -eq "2") {
            Write-Host ">> git merge --abort" -ForegroundColor Cyan
            git merge --abort
            Write-Host ">> git merge -X theirs $sourceRef --no-edit" -ForegroundColor Cyan
            git merge -X theirs $sourceRef --no-edit
            if ($LASTEXITCODE -ne 0) {
                Write-Host ""
                Write-Host "ERREUR : Même avec '-X theirs', certains conflits (ex. fichier supprimé vs modifié) nécessitent une résolution manuelle." -ForegroundColor Red
                Write-Host "Annulation propre (git merge --abort)..." -ForegroundColor Yellow
                git merge --abort 2>$null
                Return-ToOrigBranch $currentBranch $targetBranch
                Pause-Exit 1
            }
        } else {
            Write-Host ""
            Write-Host "Tu es actuellement sur la branche '$targetBranch' avec les conflits prêts à être résolus." -ForegroundColor Yellow
            Write-Host "Une fois les fichiers corrigés, exécute :" -ForegroundColor White
            Write-Host "  git add ." -ForegroundColor Cyan
            Write-Host "  git commit" -ForegroundColor Cyan
            if ($hasOrigin) {
                Write-Host "  git push origin $targetBranch" -ForegroundColor Cyan
            }
            Pause-Exit 1
        }
    }

    if ($hasOrigin) {
        Write-Host ""
        Write-Host ">> git push -u origin $refspec" -ForegroundColor Cyan
        git push -u origin $refspec
        if ($LASTEXITCODE -ne 0) {
            Write-Host ""
            Write-Host "ERREUR lors du push sur GitHub (origin)." -ForegroundColor Red
            Write-Host "Quelqu'un a peut-être poussé sur '$targetBranch' entre-temps. Relance ce script pour re-synchroniser proprement." -ForegroundColor Yellow
            Pause-Exit 1
        }
    }

    Write-Host ""
    Write-Host "==============================================================" -ForegroundColor Green
    Write-Host "  SUCCES : '$sourceBranch' a été fusionnée proprement dans '$targetBranch' !" -ForegroundColor Green
    Write-Host "  Dernier commit sur '$targetBranch' : $(Get-CommitSummary "refs/heads/$targetBranch")" -ForegroundColor Green
    Write-Host "==============================================================" -ForegroundColor Green

    if (-not $isTargetCurrent -and $currentBranch) {
        Write-Host ""
        if ($targetBranch -ceq "main") {
            Write-Host "Retour automatique sur ta branche de travail '$currentBranch' (pour éviter de coder sur 'main')..." -ForegroundColor Cyan
            git checkout $currentBranch
        } else {
            Write-Host "Tu es actuellement sur la branche : $targetBranch" -ForegroundColor Cyan
            $goBack = Read-Host "Veux-tu retourner sur ta branche précédente '$currentBranch' ? (o/N)"
            if ($goBack -match '^(o|oui|y|yes)$') {
                Write-Host ">> git checkout $currentBranch" -ForegroundColor Cyan
                git checkout $currentBranch
            }
        }
    }

    Pause-Exit 0
} catch {
    Write-Host ""
    Write-Host "ERREUR INATTENDUE : $($_.Exception.Message)" -ForegroundColor Red
    Pause-Exit 1
}
