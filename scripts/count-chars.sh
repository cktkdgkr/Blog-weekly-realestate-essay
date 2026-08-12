#!/usr/bin/env bash
# count-chars.sh — 공백 제외 글자수 카운터
#
# 사용법:
#   bash scripts/count-chars.sh <파일경로> [<파일경로> ...]
#   bash scripts/count-chars.sh --section "시장 영향 분석" "전망 및 정리" <파일경로>
#
# 절대 규칙 3(근거 없는 서술 금지)에 따라, 글자수는 추정하지 말고 항상 이 스크립트로 실측한다.
#
# ⚠ 중요 — 로케일 함정:
#   컨테이너/cron 환경은 LANG이 비어 있는 경우가 많고, 그 상태의 `wc -m` 은 문자가 아니라
#   **바이트**를 센다. 한글은 UTF-8에서 3바이트라 글자수가 약 3배로 과대 계상된다.
#   따라서 python3 로 문자를 세고, python3가 없으면 LC_ALL=C.UTF-8 을 강제한 wc -m 으로 대체한다.

set -uo pipefail

# 공백 제외 문자수를 정확히 센다 (stdin → 정수)
count_stream() {
  if command -v python3 >/dev/null 2>&1; then
    python3 -c 'import sys,re; print(len(re.sub(r"\s","",sys.stdin.read())))'
  else
    LC_ALL=C.UTF-8 tr -d '[:space:]' | LC_ALL=C.UTF-8 wc -m | tr -d ' '
  fi
}

count_file() {
  local f="$1"
  if [[ ! -f "$f" ]]; then
    echo "ERROR: 파일 없음: $f" >&2
    return 1
  fi
  count_stream < "$f"
}

# 특정 섹션만 카운트 (시작 헤딩 ~ 종료 헤딩 직전)
count_section() {
  local f="$1" start="$2" end="$3"
  awk -v s="^## *$start" -v e="^## *$end" '
    $0 ~ s {inside=1}
    $0 ~ e {inside=0}
    inside {print}
  ' "$f" | count_stream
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
    status="OK"
    [[ "$pct" -lt 30 ]] && status="FAIL(30% 미만)"
    printf '%s\n  전체(공백제외): %s자\n  [%s] 섹션: %s자 (%s%%) %s\n' \
      "$f" "$total" "$start" "$sec" "$pct" "$status"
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
