#!/usr/bin/env bash
# Regenerates _data/localtier.yml by checking what is ACTUALLY PUBLISHED.
#
# The website states: "A script opens each edition's own source code, checks
# whether the feature is actually in there, and fills the row in from what it
# finds." This script is what makes that sentence true.
#
# 2026-08-26 — MECHANISM FIX. The previous version tested `[ -f connect_local.py ]`,
# i.e. presence in the local WORKING TREE. That let an UNTRACKED file count as a
# shipped capability, and it is exactly how australia was reported "wired" while
# the published repo contained no connect_local.py at all. The site makes claims
# about what the PUBLIC CAN DOWNLOAD, so the audit must test the PUBLISHED artifact.
# Generalised rule: never verify a public claim against the working tree.
#
# Three halves must all be real:
#   runtime    — brain/llm.py contains the local provider branch (checked remotely too)
#   setup      — connect_local.py exists AND IS TRACKED BY GIT (untracked != shipped)
#   published  — the remote default branch serves both brain/llm.py (_is_local_provider)
#                and connect_local.py
#
#   wired           all three -> a real, downloadable capability
#   built-unpushed  committed locally, not on the remote yet -> NOT public
#   unpublished     present on disk, never committed -> NOT public
#   planned         no runtime branch
#
# Usage: ./audit-localtier.sh [path-to-sibling-repos]   (default: ..)
set -euo pipefail

BASE="${1:-..}"
OUT="_data/localtier.yml"
ORG="Wolfgangrush"

SLUGS=(india uk eu usa singapore hongkong dubai australia)

display_name() {
  case "$1" in
    india)     printf '%s' "India" ;;
    uk)        printf '%s' "United Kingdom" ;;
    eu)        printf '%s' "European Union" ;;
    usa)       printf '%s' "United States" ;;
    singapore) printf '%s' "Singapore" ;;
    hongkong)  printf '%s' "Hong Kong" ;;
    dubai)     printf '%s' "Dubai · DIFC" ;;
    australia) printf '%s' "Australia" ;;
    *)         echo "ERROR: unknown slug '$1'" >&2; return 1 ;;
  esac
}

# Call GitHub API, saving stdout to $2. Optional Accept media type in $3.
# Returns: 0 = exists, 1 = HTTP 404 (not found), 2 = API/network error.
gh_api_get() {
  local api_path="$1" dest="$2" accept="${3:-}" err_file status
  err_file="$(mktemp)"
  set +e
  if [ -n "$accept" ]; then
    gh api -H "Accept: ${accept}" "$api_path" >"$dest" 2>"$err_file"
  else
    gh api "$api_path" >"$dest" 2>"$err_file"
  fi
  status=$?
  set -e
  if [ "$status" -eq 0 ]; then
    rm -f "$err_file"
    return 0
  fi
  if grep -q 'HTTP 404' "$err_file"; then
    rm -f "$err_file"
    return 1
  fi
  echo "ERROR: gh api failed for ${api_path} (exit ${status}):" >&2
  cat "$err_file" >&2
  rm -f "$err_file"
  return 2
}

if ! command -v gh >/dev/null 2>&1; then
  echo "ERROR: gh CLI is required to probe published repositories" >&2
  exit 1
fi

stamp="$(date +%Y-%m-%dT%H:%M:%S%z)"
tmp="$(mktemp)"
body_file="$(mktemp)"
trap 'rm -f "$tmp" "$body_file"' EXIT

{
  echo "# GENERATED — do not hand-edit."
  echo "# Written by audit-localtier.sh, which checks what each repo actually PUBLISHES."
  echo "# Regenerate before every publish. Source of truth is the published code."
  echo "# generated_at: ${stamp}"
  echo ""
} > "$tmp"

fail=0
for slug in "${SLUGS[@]}"; do
  repo="${BASE}/ai-brain-${slug}"
  pkg=""
  for cand in "ailawfirm_${slug}" "aibrain_${slug}"; do
    if [ -d "${repo}/${cand}" ]; then
      pkg="${repo}/${cand}"
      break
    fi
  done

  if [ -z "$pkg" ]; then
    echo "ERROR: ${slug}: package not found under ${repo}" >&2
    exit 1
  fi

  runtime=no; setup=no; remote_runtime=no; published=no
  if grep -q '_is_local_provider' "${pkg}/brain/llm.py" 2>/dev/null; then
    runtime=yes
  fi
  # TRACKED, not merely present — an untracked file ships to nobody.
  if [ -f "${pkg}/connect_local.py" ] && \
     git -C "$repo" ls-files --error-unmatch "$(basename "$pkg")/connect_local.py" >/dev/null 2>&1; then
    setup=yes
  fi

  # Verify remote repository access before probing paths so API/auth/network errors fail loudly.
  set +e
  gh_api_get "repos/${ORG}/ai-brain-${slug}" "$body_file"
  rc=$?
  set -e
  if [ "$rc" -ne 0 ]; then
    echo "ERROR: ${slug}: failed to reach remote repository ${ORG}/ai-brain-${slug}" >&2
    exit 1
  fi

  # Check both brain/llm.py and connect_local.py on the published remote repository.
  for cand in "ailawfirm_${slug}" "aibrain_${slug}"; do
    set +e
    gh_api_get "repos/${ORG}/ai-brain-${slug}/contents/${cand}/brain/llm.py" "$body_file" "application/vnd.github.raw+json"
    rc=$?
    set -e
    if [ "$rc" -eq 0 ]; then
      if grep -q '_is_local_provider' "$body_file"; then
        remote_runtime=yes
      fi
      break
    elif [ "$rc" -eq 2 ]; then
      exit 1
    fi
  done

  for cand in "ailawfirm_${slug}" "aibrain_${slug}"; do
    set +e
    gh_api_get "repos/${ORG}/ai-brain-${slug}/contents/${cand}/connect_local.py" "$body_file"
    rc=$?
    set -e
    if [ "$rc" -eq 0 ]; then
      published=yes
      break
    elif [ "$rc" -eq 2 ]; then
      exit 1
    fi
  done

  if   [ "$remote_runtime" = yes ] && [ "$published" = yes ]; then tier="wired"
  elif [ "$runtime" = no ] && [ "$remote_runtime" = no ];    then tier="planned"
  elif [ "$setup" = yes ];                                   then tier="built-unpushed"; fail=1
  else                                                            tier="not published yet"; fail=1
  fi

  printf '  %-11s runtime=%-3s remote_runtime=%-3s tracked=%-3s published=%-3s -> %s\n' \
    "$slug" "$runtime" "$remote_runtime" "$setup" "$published" "$tier" >&2

  name="$(display_name "$slug")"
  {
    echo "- slug: ${slug}"
    echo "  name: \"${name}\""
    echo "  local_tier: \"${tier}\""
  } >> "$tmp"
done

mv "$tmp" "$OUT"
echo "wrote ${OUT} at ${stamp}" >&2
[ "$fail" = 0 ] || echo "  ^^ at least one edition is NOT publicly downloadable — the site must say so" >&2
exit 0
