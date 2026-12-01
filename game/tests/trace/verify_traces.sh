#!/usr/bin/env bash
# Verification deterministe et segmentee des traces de combat OKELUN.
# Executables a l'identique en local et dans GitHub Actions (.github/workflows/android-build.yml).
#
# Controles obligatoires :
#   1. Integrite structurelle (4 scenarios, 9 900 frames exactes, format valide, 0 troncature)
#   2. Reference historique : scenario "script" identique au caractere pres a version/v0.5.0
#   3. Auto-determinisme : deux executions du code courant strictement identiques (9 900 frames)
#   4. Parite visuelle : "ia-capsules" == "ia-pantins" apres retrait du seul prefixe de scenario
#   5. Baseline IA : verification des SHA-256 de "jeu", "ia-capsules", "ia-pantins" (fail-closed)
#      - Etat "pending_validation" autorise uniquement sur branche de developpement godot/*
#      - Etat "pending_validation" interdit sur main, version/* et tags v*
#
# Ce script ne modifie jamais les fichiers de trace ni ai_baseline.json.

set -euo pipefail

EXPECTED_SCRIPT=1500
EXPECTED_JEU=3600
EXPECTED_IA_CAP=2400
EXPECTED_IA_PAN=2400
EXPECTED_TOTAL=9900

RUN1=""
RUN2=""
REF_V050=""
BASELINE=""
REPORT=""
GIT_REF=""
BASE_REF=""
GODOT_VERSION=""

usage() {
  cat <<'EOF' >&2
Usage: verify_traces.sh \
  --current-run1 <fichier> \
  --current-run2 <fichier> \
  --reference-v050 <fichier> \
  --baseline <ai_baseline.json> \
  --report <trace-report.txt> \
  [--git-ref <ref>] \
  [--base-ref <ref>] \
  [--godot-version <version>]
EOF
  exit 2
}

while [[ $# -gt 0 ]]; do
  case "$1" in
    --current-run1)   [[ $# -ge 2 ]] || { echo "::error::Valeur manquante pour l'argument : $1" >&2; usage; }; RUN1="$2"; shift 2 ;;
    --current-run2)   [[ $# -ge 2 ]] || { echo "::error::Valeur manquante pour l'argument : $1" >&2; usage; }; RUN2="$2"; shift 2 ;;
    --reference-v050) [[ $# -ge 2 ]] || { echo "::error::Valeur manquante pour l'argument : $1" >&2; usage; }; REF_V050="$2"; shift 2 ;;
    --baseline)       [[ $# -ge 2 ]] || { echo "::error::Valeur manquante pour l'argument : $1" >&2; usage; }; BASELINE="$2"; shift 2 ;;
    --report)         [[ $# -ge 2 ]] || { echo "::error::Valeur manquante pour l'argument : $1" >&2; usage; }; REPORT="$2"; shift 2 ;;
    --git-ref)        [[ $# -ge 2 ]] || { echo "::error::Valeur manquante pour l'argument : $1" >&2; usage; }; GIT_REF="$2"; shift 2 ;;
    --base-ref)       [[ $# -ge 2 ]] || { echo "::error::Valeur manquante pour l'argument : $1" >&2; usage; }; BASE_REF="$2"; shift 2 ;;
    --godot-version)  [[ $# -ge 2 ]] || { echo "::error::Valeur manquante pour l'argument : $1" >&2; usage; }; GODOT_VERSION="$2"; shift 2 ;;
    -h|--help)        usage ;;
    *)                echo "::error::Argument inconnu : $1" >&2; usage ;;
  esac
done

if [[ -z "$RUN1" || -z "$RUN2" || -z "$REF_V050" || -z "$BASELINE" || -z "$REPORT" ]]; then
  echo "::error::Arguments obligatoires manquants" >&2
  usage
fi

if ! command -v jq >/dev/null 2>&1; then
  echo "::error::L'outil 'jq' est requis pour valider $BASELINE" >&2
  exit 1
fi

TMPDIR_WORK="$(mktemp -d)"
cleanup() {
  rm -rf "$TMPDIR_WORK"
}
trap cleanup EXIT

OVERALL_FAIL=0
PENDING_BANNER=0

ST_STRUCTURE="PASS"
ST_HISTORICAL="SKIPPED"
ST_DETERMINISM="SKIPPED"
ST_PARITY="SKIPPED"
ST_BASELINE="SKIPPED"

STRUCTURE_NOTES=()
DIVERGENCE_NOTES=()
BASELINE_NOTES=()

BL_STATUS="(inconnu)"
BL_MISSION="(inconnu)"
BL_REF_COMMIT="(aucun)"
BL_VALIDATED="(inconnu)"
BL_GODOT="(inconnu)"
BL_REASON=""

SHA_RUN1="(non calcule)"
SHA_RUN2="(non calcule)"
SHA_V050="(non calcule)"
SHA_SCRIPT="(non calcule)"
SHA_JEU="(non calcule)"
SHA_IA_CAP="(non calcule)"
SHA_IA_PAN="(non calcule)"

EXP_SHA_JEU=""
EXP_SHA_IA_CAP=""
EXP_SHA_IA_PAN=""

CNT_RUN1_TOTAL=0
CNT_RUN2_TOTAL=0
CNT_V050_TOTAL=0
CNT_RUN1_SCRIPT=0
CNT_RUN1_JEU=0
CNT_RUN1_IA_CAP=0
CNT_RUN1_IA_PAN=0
CNT_V050_SCRIPT=0

file_sha256() {
  sha256sum "$1" | awk '{print $1}'
}

# Extrait la premiere ligne divergente entre deux fichiers de meme format.
# Usage: record_first_diff <file_expected> <file_actual> <label> [mode]
# mode = "tagged" (defaut : "<scenario> frame <N>") ou "parity" ("ia-capsules vs ia-pantins — frame <N>")
record_first_diff() {
  local expected_file="$1"
  local actual_file="$2"
  local label="$3"
  local mode="${4:-tagged}"
  local info
  info="$(awk '
    NR == FNR { exp_lines[NR] = $0; exp_n = NR; next }
    {
      act_n = FNR
      if (!(FNR in exp_lines) || exp_lines[FNR] != $0) {
        printf "ligne=%d\nattendu=%s\nobserve=%s\n", FNR, (FNR in exp_lines ? exp_lines[FNR] : "<EOF>"), $0
        found = 1
        exit
      }
    }
    END {
      if (!found && exp_n != act_n) {
        n = (exp_n < act_n ? exp_n : act_n) + 1
        printf "ligne=%d\nattendu=%s\nobserve=%s\n", n, (n in exp_lines ? exp_lines[n] : "<EOF>"), "<EOF>"
      }
    }
  ' "$expected_file" "$actual_file")"
  local line_no exp_line act_line first_frame
  line_no="$(printf '%s\n' "$info" | sed -n '1s/^ligne=//p')"
  exp_line="$(printf '%s\n' "$info" | sed -n '2s/^attendu=//p')"
  act_line="$(printf '%s\n' "$info" | sed -n '3s/^observe=//p')"
  if [[ "$mode" == "parity" ]]; then
    local frame_num
    frame_num="$(printf '%s\n' "$act_line" | awk '{print $1}')"
    first_frame="ia-capsules vs ia-pantins — frame ${frame_num:-?}"
  else
    first_frame="$(printf '%s\n' "$act_line" | awk '{print $1 " frame " $2}')"
  fi
  DIVERGENCE_NOTES+=("[$label] 1re divergence a la ligne ${line_no:-?} (${first_frame:-?})")
  DIVERGENCE_NOTES+=("  attendu/ref : ${exp_line}")
  DIVERGENCE_NOTES+=("  observe     : ${act_line}")
}

# Valide la structure complete d'un fichier de trace :
# - existe, non vide, sans CRLF
# - 9 900 lignes exactement
# - chaque ligne conforme au format de combat_trace.gd
# - 4 scenarios exacts avec indices de frames continus 0..N-1
validate_trace_file() {
  local path="$1"
  local label="$2"
  local out_prefix="$3"

  if [[ ! -f "$path" ]]; then
    STRUCTURE_NOTES+=("[$label] fichier introuvable : $path")
    return 1
  fi
  if [[ ! -s "$path" ]]; then
    STRUCTURE_NOTES+=("[$label] fichier vide : $path")
    return 1
  fi
  if LC_ALL=C grep -q $'\r' "$path"; then
    STRUCTURE_NOTES+=("[$label] fins de ligne CRLF detectees (LF strict requis)")
    return 1
  fi

  local total
  total="$(wc -l < "$path" | tr -d ' ')"
  if [[ "$total" -ne "$EXPECTED_TOTAL" ]]; then
    STRUCTURE_NOTES+=("[$label] nombre total de lignes invalide : $total (attendu $EXPECTED_TOTAL)")
    return 1
  fi

  local awk_err
  if ! awk_err="$(awk \
    -v exp_script="$EXPECTED_SCRIPT" \
    -v exp_jeu="$EXPECTED_JEU" \
    -v exp_cap="$EXPECTED_IA_CAP" \
    -v exp_pan="$EXPECTED_IA_PAN" \
    '
    BEGIN {
      valid["script"] = 1; valid["jeu"] = 1; valid["ia-capsules"] = 1; valid["ia-pantins"] = 1
      line_re = "^(script|jeu|ia-capsules|ia-pantins) [0-9]+ \\| -?[0-9]+ [0-9]+ (-?[0-9]+\\.[0-9]{6} ){6}-?[0-9]+\\.[0-9]{4} -?[0-9]+\\.[0-9] -?[0-9]+\\.[0-9]{6} \\| -?[0-9]+ [0-9]+ (-?[0-9]+\\.[0-9]{6} ){6}-?[0-9]+\\.[0-9]{4} -?[0-9]+\\.[0-9] -?[0-9]+\\.[0-9]{6} \\| (true|false) [^ ]+ -?[0-9]+\\.[0-9]{4}$"
    }
    {
      if ($0 !~ line_re) {
        printf "ligne %d mal formee : %s\n", NR, $0
        exit 1
      }
      tag = $1
      frame = $2 + 0
      expected_f = cnt[tag] + 0
      if (frame != expected_f) {
        printf "scenario %s : frame %d attendue, %d trouvee (ligne %d)\n", tag, expected_f, frame, NR
        exit 1
      }
      cnt[tag] = expected_f + 1
    }
    END {
      if (cnt["script"] + 0 != exp_script)      { printf "script=%d (attendu %d)\n", cnt["script"]+0, exp_script; exit 1 }
      if (cnt["jeu"] + 0 != exp_jeu)            { printf "jeu=%d (attendu %d)\n", cnt["jeu"]+0, exp_jeu; exit 1 }
      if (cnt["ia-capsules"] + 0 != exp_cap)    { printf "ia-capsules=%d (attendu %d)\n", cnt["ia-capsules"]+0, exp_cap; exit 1 }
      if (cnt["ia-pantins"] + 0 != exp_pan)     { printf "ia-pantins=%d (attendu %d)\n", cnt["ia-pantins"]+0, exp_pan; exit 1 }
    }
  ' "$path")"; then
    STRUCTURE_NOTES+=("[$label] anomalie structurelle : $awk_err")
    return 1
  fi

  grep '^script ' "$path" > "${out_prefix}_script.txt"
  grep '^jeu ' "$path" > "${out_prefix}_jeu.txt"
  grep '^ia-capsules ' "$path" > "${out_prefix}_ia-capsules.txt"
  grep '^ia-pantins ' "$path" > "${out_prefix}_ia-pantins.txt"
  return 0
}

# ---------------------------------------------------------------------------
# 1. Integrite structurelle
# ---------------------------------------------------------------------------
[[ -f "$RUN1" ]] && CNT_RUN1_TOTAL="$(wc -l < "$RUN1" | tr -d ' ')" && SHA_RUN1="$(file_sha256 "$RUN1")"
[[ -f "$RUN2" ]] && CNT_RUN2_TOTAL="$(wc -l < "$RUN2" | tr -d ' ')" && SHA_RUN2="$(file_sha256 "$RUN2")"
[[ -f "$REF_V050" ]] && CNT_V050_TOTAL="$(wc -l < "$REF_V050" | tr -d ' ')" && SHA_V050="$(file_sha256 "$REF_V050")"

STRUCT_OK=1
if ! validate_trace_file "$RUN1" "run1" "$TMPDIR_WORK/run1"; then STRUCT_OK=0; fi
if ! validate_trace_file "$RUN2" "run2" "$TMPDIR_WORK/run2"; then STRUCT_OK=0; fi
if ! validate_trace_file "$REF_V050" "v0.5.0" "$TMPDIR_WORK/v050"; then STRUCT_OK=0; fi

if [[ "$STRUCT_OK" -ne 1 ]]; then
  ST_STRUCTURE="FAIL"
  OVERALL_FAIL=1
  echo "::error title=Integrite structurelle des traces::Echec de validation structurelle des traces"
  for note in "${STRUCTURE_NOTES[@]}"; do
    echo "  - $note" >&2
  done
else
  CNT_RUN1_SCRIPT="$(wc -l < "$TMPDIR_WORK/run1_script.txt" | tr -d ' ')"
  CNT_RUN1_JEU="$(wc -l < "$TMPDIR_WORK/run1_jeu.txt" | tr -d ' ')"
  CNT_RUN1_IA_CAP="$(wc -l < "$TMPDIR_WORK/run1_ia-capsules.txt" | tr -d ' ')"
  CNT_RUN1_IA_PAN="$(wc -l < "$TMPDIR_WORK/run1_ia-pantins.txt" | tr -d ' ')"
  CNT_V050_SCRIPT="$(wc -l < "$TMPDIR_WORK/v050_script.txt" | tr -d ' ')"

  SHA_SCRIPT="$(file_sha256 "$TMPDIR_WORK/run1_script.txt")"
  SHA_JEU="$(file_sha256 "$TMPDIR_WORK/run1_jeu.txt")"
  SHA_IA_CAP="$(file_sha256 "$TMPDIR_WORK/run1_ia-capsules.txt")"
  SHA_IA_PAN="$(file_sha256 "$TMPDIR_WORK/run1_ia-pantins.txt")"
fi

# ---------------------------------------------------------------------------
# 2. Reference historique : scenario "script" vs version/v0.5.0
# ---------------------------------------------------------------------------
if [[ "$STRUCT_OK" -eq 1 ]]; then
  if cmp -s "$TMPDIR_WORK/v050_script.txt" "$TMPDIR_WORK/run1_script.txt"; then
    ST_HISTORICAL="PASS"
  else
    ST_HISTORICAL="FAIL"
    OVERALL_FAIL=1
    record_first_diff "$TMPDIR_WORK/v050_script.txt" "$TMPDIR_WORK/run1_script.txt" "reference-historique-script"
    echo "::error title=Reference historique V0.5.0::Le scenario 'script' diverge de version/v0.5.0"
    diff -u "$TMPDIR_WORK/v050_script.txt" "$TMPDIR_WORK/run1_script.txt" | head -n 20 >&2 || true
  fi
fi

# ---------------------------------------------------------------------------
# 3. Auto-determinisme : run1 vs run2 (9 900 frames)
# ---------------------------------------------------------------------------
if [[ "$STRUCT_OK" -eq 1 ]]; then
  if cmp -s "$RUN1" "$RUN2"; then
    ST_DETERMINISM="PASS"
  else
    ST_DETERMINISM="FAIL"
    OVERALL_FAIL=1
    record_first_diff "$RUN1" "$RUN2" "auto-determinisme"
    echo "::error title=Auto-determinisme::Deux executions identiques du build courant ont produit des traces differentes"
    diff -u "$RUN1" "$RUN2" | head -n 20 >&2 || true
  fi
fi

# ---------------------------------------------------------------------------
# 4. Parite capsules / pantins : ia-capsules vs ia-pantins (sans prefixe)
# ---------------------------------------------------------------------------
if [[ "$STRUCT_OK" -eq 1 ]]; then
  sed 's/^ia-capsules //' "$TMPDIR_WORK/run1_ia-capsules.txt" > "$TMPDIR_WORK/parity_cap.txt"
  sed 's/^ia-pantins //' "$TMPDIR_WORK/run1_ia-pantins.txt" > "$TMPDIR_WORK/parity_pan.txt"
  if cmp -s "$TMPDIR_WORK/parity_cap.txt" "$TMPDIR_WORK/parity_pan.txt"; then
    ST_PARITY="PASS"
  else
    ST_PARITY="FAIL"
    OVERALL_FAIL=1
    record_first_diff "$TMPDIR_WORK/parity_cap.txt" "$TMPDIR_WORK/parity_pan.txt" "parite-capsules-pantins" "parity"
    echo "::error title=Parite visuelle::Les traces 'ia-capsules' et 'ia-pantins' divergent"
    diff -u "$TMPDIR_WORK/parity_cap.txt" "$TMPDIR_WORK/parity_pan.txt" | head -n 20 >&2 || true
  fi
fi

# ---------------------------------------------------------------------------
# 5. Baseline IA (fail-closed)
# ---------------------------------------------------------------------------
BL_ERROR_EMITTED=0

validate_baseline() {
  if [[ ! -f "$BASELINE" || ! -s "$BASELINE" ]]; then
    BASELINE_NOTES+=("Fichier baseline absent ou vide : $BASELINE")
    return 1
  fi
  if ! jq empty "$BASELINE" >/dev/null 2>&1; then
    BASELINE_NOTES+=("Fichier baseline JSON invalide : $BASELINE")
    return 1
  fi

  # Verification explicite de la structure objet avant tout acces aux proprietes.
  if ! jq -e 'type == "object"' "$BASELINE" >/dev/null 2>&1; then
    BASELINE_NOTES+=("Structure JSON invalide : la racine doit etre un objet")
    return 1
  fi
  if ! jq -e 'has("scenarios") and (.scenarios | type) == "object"' "$BASELINE" >/dev/null 2>&1; then
    BASELINE_NOTES+=("Structure JSON invalide : le champ 'scenarios' doit etre un objet")
    return 1
  fi

  local sc
  for sc in "jeu" "ia-capsules" "ia-pantins"; do
    if ! jq -e --arg s "$sc" '(.scenarios | has($s)) and (.scenarios[$s] | type) == "object"' "$BASELINE" >/dev/null 2>&1; then
      BASELINE_NOTES+=("Structure JSON invalide : scenarios[\"$sc\"] doit etre un objet")
      return 1
    fi
    if ! jq -e --arg s "$sc" '(.scenarios[$s] | has("frames")) and (.scenarios[$s].frames | type) == "number"' "$BASELINE" >/dev/null 2>&1; then
      BASELINE_NOTES+=("Type JSON invalide : scenarios[\"$sc\"].frames doit etre un nombre")
      return 1
    fi
    if ! jq -e --arg s "$sc" '(.scenarios[$s] | has("sha256")) and (.scenarios[$s].sha256 | type) == "string"' "$BASELINE" >/dev/null 2>&1; then
      BASELINE_NOTES+=("Type JSON invalide : scenarios[\"$sc\"].sha256 doit etre une chaine")
      return 1
    fi
  done

  if ! jq -e 'has("schema_version") and (.schema_version | type) == "number" and .schema_version == 1' "$BASELINE" >/dev/null 2>&1; then
    BASELINE_NOTES+=("Champ 'schema_version' invalide (nombre entier 1 attendu)")
    return 1
  fi
  if ! jq -e 'has("status") and (.status | type) == "string"' "$BASELINE" >/dev/null 2>&1; then
    BASELINE_NOTES+=("Champ 'status' manquant ou non chaine dans $BASELINE")
    return 1
  fi
  if ! jq -e 'has("mission") and (.mission | type) == "string" and (.mission | length) > 0' "$BASELINE" >/dev/null 2>&1; then
    BASELINE_NOTES+=("Champ 'mission' manquant, vide ou non chaine dans $BASELINE")
    return 1
  fi
  if ! jq -e 'has("godot_version") and (.godot_version | type) == "string" and (.godot_version | length) > 0' "$BASELINE" >/dev/null 2>&1; then
    BASELINE_NOTES+=("Champ 'godot_version' manquant, vide ou non chaine dans $BASELINE")
    return 1
  fi
  if ! jq -e 'has("validated_on_android") and (.validated_on_android | type) == "boolean"' "$BASELINE" >/dev/null 2>&1; then
    BASELINE_NOTES+=("Champ 'validated_on_android' manquant ou non booleen dans $BASELINE")
    return 1
  fi
  if ! jq -e 'has("reference_commit") and (.reference_commit | type) == "string"' "$BASELINE" >/dev/null 2>&1; then
    BASELINE_NOTES+=("Champ 'reference_commit' manquant ou non chaine dans $BASELINE")
    return 1
  fi
  if ! jq -e '(has("reason") | not) or (.reason | type) == "string"' "$BASELINE" >/dev/null 2>&1; then
    BASELINE_NOTES+=("Champ optionnel 'reason' doit etre une chaine dans $BASELINE")
    return 1
  fi

  BL_STATUS="$(jq -r '.status' "$BASELINE")"
  BL_MISSION="$(jq -r '.mission' "$BASELINE")"
  BL_REF_COMMIT="$(jq -r '.reference_commit' "$BASELINE")"
  BL_VALIDATED="$(jq -r '.validated_on_android | tostring' "$BASELINE")"
  BL_GODOT="$(jq -r '.godot_version' "$BASELINE")"
  BL_REASON="$(jq -r '.reason // ""' "$BASELINE")"

  if [[ -n "$GODOT_VERSION" && "$BL_GODOT" != "$GODOT_VERSION" ]]; then
    BASELINE_NOTES+=("Avertissement : godot_version baseline ($BL_GODOT) != Godot courant ($GODOT_VERSION)")
    echo "::warning title=Version Godot baseline::baseline=$BL_GODOT vs courant=$GODOT_VERSION"
  fi

  local f_jeu f_cap f_pan
  f_jeu="$(jq -r '.scenarios["jeu"].frames | tostring' "$BASELINE")"
  f_cap="$(jq -r '.scenarios["ia-capsules"].frames | tostring' "$BASELINE")"
  f_pan="$(jq -r '.scenarios["ia-pantins"].frames | tostring' "$BASELINE")"
  if [[ "$f_jeu" != "$EXPECTED_JEU" || "$f_cap" != "$EXPECTED_IA_CAP" || "$f_pan" != "$EXPECTED_IA_PAN" ]]; then
    BASELINE_NOTES+=("Nombre de frames declare dans la baseline incoherente (jeu=$f_jeu, ia-capsules=$f_cap, ia-pantins=$f_pan)")
    return 1
  fi

  EXP_SHA_JEU="$(jq -r '.scenarios["jeu"].sha256' "$BASELINE")"
  EXP_SHA_IA_CAP="$(jq -r '.scenarios["ia-capsules"].sha256' "$BASELINE")"
  EXP_SHA_IA_PAN="$(jq -r '.scenarios["ia-pantins"].sha256' "$BASELINE")"

  case "$BL_STATUS" in
    locked)
      if [[ "$BL_VALIDATED" != "true" ]]; then
        BASELINE_NOTES+=("Incoherence : status=locked exige validated_on_android=true")
        return 1
      fi
      if [[ ! "$BL_REF_COMMIT" =~ ^[0-9a-f]{40}$ ]]; then
        BASELINE_NOTES+=("Incoherence : status=locked exige un reference_commit SHA-1 complet (40 hex), trouve '$BL_REF_COMMIT'")
        return 1
      fi
      for entry in "jeu:$EXP_SHA_JEU" "ia-capsules:$EXP_SHA_IA_CAP" "ia-pantins:$EXP_SHA_IA_PAN"; do
        local name="${entry%%:*}"
        local hash="${entry#*:}"
        if [[ ! "$hash" =~ ^[0-9a-f]{64}$ ]]; then
          BASELINE_NOTES+=("SHA-256 invalide dans la baseline pour $name : '$hash'")
          return 1
        fi
      done
      if [[ "$STRUCT_OK" -ne 1 ]]; then
        BASELINE_NOTES+=("Comparaison des SHA-256 ignoree car l'integrite structurelle a echoue")
        return 1
      fi
      local mismatch=0
      if [[ "$SHA_JEU" != "$EXP_SHA_JEU" ]]; then
        BASELINE_NOTES+=("DIVERGENCE scenario jeu : attendu=$EXP_SHA_JEU observe=$SHA_JEU")
        DIVERGENCE_NOTES+=("[baseline-ia] scenario jeu diverge de la baseline $BL_MISSION (reference_commit=$BL_REF_COMMIT)")
        mismatch=1
      fi
      if [[ "$SHA_IA_CAP" != "$EXP_SHA_IA_CAP" ]]; then
        BASELINE_NOTES+=("DIVERGENCE scenario ia-capsules : attendu=$EXP_SHA_IA_CAP observe=$SHA_IA_CAP")
        DIVERGENCE_NOTES+=("[baseline-ia] scenario ia-capsules diverge de la baseline $BL_MISSION (reference_commit=$BL_REF_COMMIT)")
        mismatch=1
      fi
      if [[ "$SHA_IA_PAN" != "$EXP_SHA_IA_PAN" ]]; then
        BASELINE_NOTES+=("DIVERGENCE scenario ia-pantins : attendu=$EXP_SHA_IA_PAN observe=$SHA_IA_PAN")
        DIVERGENCE_NOTES+=("[baseline-ia] scenario ia-pantins diverge de la baseline $BL_MISSION (reference_commit=$BL_REF_COMMIT)")
        mismatch=1
      fi
      if [[ "$mismatch" -ne 0 ]]; then
        BL_ERROR_EMITTED=1
        echo "::error title=Baseline IA::Divergence detectee par rapport a la baseline verrouillee ($BL_MISSION, commit $BL_REF_COMMIT)"
        return 1
      fi
      BASELINE_NOTES+=("Tous les SHA-256 IA correspondent exactement a la baseline verrouillee ($BL_MISSION).")
      return 0
      ;;
    pending_validation)
      PENDING_BANNER=1
      if [[ "$BL_VALIDATED" != "false" ]]; then
        BASELINE_NOTES+=("Incoherence : status=pending_validation exige validated_on_android=false")
        return 1
      fi
      if [[ -n "$BL_REF_COMMIT" ]]; then
        BASELINE_NOTES+=("Incoherence : status=pending_validation exige reference_commit vide, trouve '$BL_REF_COMMIT'")
        return 1
      fi
      for entry in "jeu:$EXP_SHA_JEU" "ia-capsules:$EXP_SHA_IA_CAP" "ia-pantins:$EXP_SHA_IA_PAN"; do
        local name="${entry%%:*}"
        local hash="${entry#*:}"
        if [[ -n "$hash" ]]; then
          BASELINE_NOTES+=("Incoherence : status=pending_validation exige sha256 vide pour $name, trouve '$hash'")
          return 1
        fi
      done
      # Autorise UNIQUEMENT sur une branche de developpement godot/* (ou PR ciblant godot/*).
      local allowed=0
      if [[ "$GIT_REF" =~ ^refs/heads/godot/.+ ]]; then
        allowed=1
      elif [[ "$GIT_REF" =~ ^refs/pull/[0-9]+/merge$ && "$BASE_REF" =~ ^godot/.+ ]]; then
        allowed=1
      fi
      if [[ "$allowed" -ne 1 ]]; then
        BASELINE_NOTES+=("BLOQUE : status=pending_validation est strictement interdit hors branche de developpement godot/* (git_ref='${GIT_REF:-<vide>}', base_ref='${BASE_REF:-<vide>}').")
        BL_ERROR_EMITTED=1
        echo "::error title=Baseline non verrouillee::PENDING ANDROID VALIDATION est interdit sur main, version/*, les tags de release ou une ref non autorisee (ref='${GIT_REF:-<vide>}', base='${BASE_REF:-<vide>}')"
        return 1
      fi
      BASELINE_NOTES+=("PENDING ANDROID VALIDATION : baseline IA non encore verrouillee pour la mission $BL_MISSION (autorise uniquement sur branche de developpement $GIT_REF).")
      [[ -n "$BL_REASON" ]] && BASELINE_NOTES+=("Motif : $BL_REASON")
      echo "::warning title=PENDING ANDROID VALIDATION::Baseline IA en attente de validation physique Android pour $BL_MISSION (verrouillage obligatoire apres test telephone)"
      return 2
      ;;
    *)
      BASELINE_NOTES+=("Statut baseline inconnu : '$BL_STATUS' (attendu 'locked' ou 'pending_validation')")
      return 1
      ;;
  esac
}

set +e
validate_baseline
BL_RC=$?
set -e

case "$BL_RC" in
  0)
    ST_BASELINE="PASS"
    ;;
  2)
    ST_BASELINE="PENDING_VALIDATION"
    ;;
  *)
    ST_BASELINE="FAIL"
    OVERALL_FAIL=1
    if [[ "$BL_ERROR_EMITTED" -eq 0 ]]; then
      echo "::error title=Baseline IA invalide::Echec du controle baseline ($BASELINE)"
    fi
    for note in "${BASELINE_NOTES[@]}"; do
      echo "  - $note" >&2
    done
    ;;
esac

# ---------------------------------------------------------------------------
# Generation du rapport complet (toujours ecrit, meme en cas d'echec)
# ---------------------------------------------------------------------------
OVERALL_LABEL="PASS"
if [[ "$OVERALL_FAIL" -ne 0 ]]; then
  OVERALL_LABEL="FAIL"
elif [[ "$PENDING_BANNER" -eq 1 ]]; then
  OVERALL_LABEL="PASS (PENDING ANDROID VALIDATION)"
fi

mkdir -p "$(dirname "$REPORT")"
{
  echo "========================================================================"
  echo "OKELUN — RAPPORT DE VERIFICATION DES TRACES DETERMINISTES"
  echo "========================================================================"
  echo "Statut global        : $OVERALL_LABEL"
  if [[ "$PENDING_BANNER" -eq 1 ]]; then
    echo "ETAT BASELINE        : *** PENDING ANDROID VALIDATION ***"
  fi
  echo "Branche / Ref Git    : ${GIT_REF:-<non specifiee>}"
  [[ -n "$BASE_REF" ]] && echo "Branche cible PR     : $BASE_REF"
  echo "Godot                : ${GODOT_VERSION:-<non specifie>}"
  echo ""
  echo "--- 1. Statut des controles ---"
  echo "  [1] Integrite structurelle (4 scenarios, 9900 frames) : $ST_STRUCTURE"
  echo "  [2] Reference historique (script vs version/v0.5.0)   : $ST_HISTORICAL"
  echo "  [3] Auto-determinisme (run1 vs run2)                  : $ST_DETERMINISM"
  echo "  [4] Parite visuelle (ia-capsules vs ia-pantins)       : $ST_PARITY"
  echo "  [5] Baseline IA (jeu, ia-capsules, ia-pantins)        : $ST_BASELINE"
  echo ""
  echo "--- 2. Frames verifiees ---"
  echo "  run1 total           : $CNT_RUN1_TOTAL / $EXPECTED_TOTAL"
  echo "  run2 total           : $CNT_RUN2_TOTAL / $EXPECTED_TOTAL"
  echo "  version/v0.5.0 total : $CNT_V050_TOTAL / $EXPECTED_TOTAL"
  echo "  script               : $CNT_RUN1_SCRIPT / $EXPECTED_SCRIPT (v0.5.0: $CNT_V050_SCRIPT)"
  echo "  jeu                  : $CNT_RUN1_JEU / $EXPECTED_JEU"
  echo "  ia-capsules          : $CNT_RUN1_IA_CAP / $EXPECTED_IA_CAP"
  echo "  ia-pantins           : $CNT_RUN1_IA_PAN / $EXPECTED_IA_PAN"
  echo ""
  echo "--- 3. Empreintes SHA-256 observees ---"
  echo "  trace-complete-run1  : $SHA_RUN1"
  echo "  trace-complete-run2  : $SHA_RUN2"
  echo "  trace-complete-v050  : $SHA_V050"
  echo "  script               : $SHA_SCRIPT"
  echo "  jeu                  : $SHA_JEU"
  echo "  ia-capsules          : $SHA_IA_CAP"
  echo "  ia-pantins           : $SHA_IA_PAN"
  echo ""
  echo "--- 4. Baseline IA ($BASELINE) ---"
  echo "  status               : $BL_STATUS"
  echo "  mission              : $BL_MISSION"
  echo "  reference_commit     : ${BL_REF_COMMIT:-<non verrouille>}"
  echo "  validated_on_android : $BL_VALIDATED"
  echo "  godot_version        : $BL_GODOT"
  if [[ "$BL_STATUS" == "locked" ]]; then
    echo "  attendu jeu          : $EXP_SHA_JEU"
    echo "  attendu ia-capsules  : $EXP_SHA_IA_CAP"
    echo "  attendu ia-pantins   : $EXP_SHA_IA_PAN"
  elif [[ "$PENDING_BANNER" -eq 1 ]]; then
    echo "  indicateur           : PENDING ANDROID VALIDATION"
  fi
  if [[ ${#BASELINE_NOTES[@]} -gt 0 ]]; then
    for note in "${BASELINE_NOTES[@]}"; do
      echo "  note                 : $note"
    done
  fi
  if [[ ${#STRUCTURE_NOTES[@]} -gt 0 ]]; then
    echo ""
    echo "--- 5. Anomalies structurelles ---"
    for note in "${STRUCTURE_NOTES[@]}"; do
      echo "  - $note"
    done
  fi
  if [[ ${#DIVERGENCE_NOTES[@]} -gt 0 ]]; then
    echo ""
    echo "--- 6. Premieres divergences detectees ---"
    for note in "${DIVERGENCE_NOTES[@]}"; do
      echo "  $note"
    done
  fi
  echo "========================================================================"
} > "$REPORT"

cat "$REPORT"

if [[ "$OVERALL_FAIL" -ne 0 ]]; then
  exit 1
fi
exit 0
