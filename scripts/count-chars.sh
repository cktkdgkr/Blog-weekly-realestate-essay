#!/usr/bin/env bash
# count-chars.sh — 공백 제외 글자수 카운터
#
# 사용법:
#   bash scripts/count-chars.sh <파일경로> [<파일경로> ...]
#   bash scripts/count-chars.sh --section "시장 영향 분석" "전망 및 정리" <파일경로>
#
# 절대 규칙 3(근거 없는 서술 금지)에 따라, 글자수는 추정하지 말고 항상 이 스크립트로 실측한다.

set -uo pipefail

count_file() {
  local f="$1"
  if [[ ! -f "$f" ]]; then
    echo "ERROR: 파일 없음: $f" >&2
    return 1
  fi
  tr -d '[:space:]' < "$f" | wc -m | tr -d ' '
}

# 특정 섹션만 카운트 (시작 헤딩 ~ 종료 헤딩 직전)
count_section() {
  local f="$1" start="$2" end="$3"
  awk -v s="^## *$start" -v e="^## *$end" '
    $0 ~ s {inside=1}
    $0 ~ e {inside=0}
    inside {print}
  ' "$f" | tr -d '[:space:]' | wc -m | tr -d ' '
}

if [[ "${1:-}" == "--section" ]]; then
  shift
  start="$1"; end="$2"; shift 2
  for f in "$@"; do
    total=$(count_file "$f") || continue
    sec=$(count_section "$f" "$start" "$end")
    pct=0
    if [[ "$total" -gt 0 ]]; then
      pct=$(( sec * 100 / total ))
    fi
    printf '%s\n  전체(공백제외): %s자\n  [%s] 섹션: %s자 (%s%%)\n' "$f" "$total" "$start" "$sec" "$pct"
  done
  exit 0
fi

if [[ $# -eq 0 ]]; then
  echo "사용법: bash scripts/count-chars.sh <파일경로> [...]" >&2
  exit 2
fi

for f in "$@"; do
  n=$(count_file "$f") || continue
  status="OK"
  if   [[ "$n" -lt 500  ]]; then status="FAIL(500자 미만 — 절대 최소선 위반)"
  elif [[ "$n" -lt 1500 ]]; then status="WARN(목표 1500자 미달)"
  elif [[ "$n" -gt 2500 ]]; then status="WARN(목표 2500자 초과)"
  fi
  printf '%s\t%s자\t%s\n' "$f" "$n" "$status"
done
