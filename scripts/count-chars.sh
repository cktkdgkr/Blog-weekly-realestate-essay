#!/usr/bin/env bash
# count-chars.sh — 공백 제외 글자수 카운터 / 통합 보고서 검수기
#
# 사용법:
#   bash scripts/count-chars.sh <파일경로> [...]                     글자수만
#   bash scripts/count-chars.sh --section "향후 전망" "참고 기사" <파일>  섹션 비중
#   bash scripts/count-chars.sh --report <보고서경로>                  통합 보고서 전체 검수
#
# 절대 규칙 3(근거 없는 서술 금지)에 따라, 글자수는 추정하지 말고 항상 이 스크립트로 실측한다.
#
# ⚠ 중요 — 로케일 함정:
#   컨테이너/cron 환경은 LANG이 비어 있는 경우가 많고, 그 상태의 `wc -m` 은 문자가 아니라
#   **바이트**를 센다. 한글은 UTF-8에서 3바이트라 글자수가 약 3배로 과대 계상된다.
#   따라서 python3 로 문자를 세고, python3가 없으면 LC_ALL=C.UTF-8 을 강제한 wc -m 으로 대체한다.

set -uo pipefail

# 통합 보고서 기준
MIN_TOTAL=1500      # 절대 최소선
TARGET_LO=2500      # 목표 하한 (2026-08-26 개정: 이슈 요약을 1/3로 줄임)
TARGET_HI=4500      # 목표 상한
MIN_OUTLOOK_PCT=30  # "향후 전망" 최소 비중(%)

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

# ── --report: 통합 보고서 전체 검수 ──
if [[ "${1:-}" == "--report" ]]; then
  f="${2:?사용법: bash scripts/count-chars.sh --report <보고서경로>}"
  [[ -f "$f" ]] || { echo "ERROR: 파일 없음: $f" >&2; exit 1; }
  fail=0

  total=$(count_file "$f")
  outlook=$(count_section "$f" "향후 전망" "참고 기사")
  # 참고 기사 섹션은 URL 덩어리라 분모에 넣으면 비중이 왜곡된다.
  # 향후 전망 비중은 "본문"(참고 기사 제외) 대비로 계산한다.
  refs=$(awk '/^## *참고 기사/{f=1} f{print}' "$f" | count_stream)
  body=$(( total - refs ))
  pct=0; [[ "$body" -gt 0 ]] && pct=$(( outlook * 100 / body ))

  echo "── 통합 보고서 검수: $f"

  printf '  ① 전체 글자수(공백 제외) : %s자  ' "$total"
  if   [[ "$total" -lt "$MIN_TOTAL"  ]]; then echo "❌ FAIL (절대 최소선 ${MIN_TOTAL}자 미달)"; fail=1
  elif [[ "$total" -lt "$TARGET_LO"  ]]; then echo "⚠ WARN (목표 ${TARGET_LO}자 미달)"
  elif [[ "$total" -gt "$TARGET_HI"  ]]; then echo "⚠ WARN (목표 ${TARGET_HI}자 초과)"
  else echo "✅ OK (목표 ${TARGET_LO}~${TARGET_HI}자)"; fi

  printf '  ② 향후 전망 비중         : %s자 / 본문 %s자 (%s%%)  ' "$outlook" "$body" "$pct"
  if [[ "$pct" -lt "$MIN_OUTLOOK_PCT" ]]; then echo "❌ FAIL (${MIN_OUTLOOK_PCT}% 미만)"; fail=1
  else echo "✅ OK"; fi

  n=$(grep -cE '(습니다|합니다|입니다|해요|예요|이에요|네요|드립니다|십시오|세요)' "$f" || true)
  printf '  ③ 경어체 위반            : %s건  ' "$n"
  if [[ "$n" -gt 0 ]]; then echo "❌ FAIL"; grep -nE '(습니다|합니다|입니다|해요|예요|이에요|네요|드립니다|십시오|세요)' "$f" | sed 's/^/       /'; fail=1
  else echo "✅ OK"; fi

  # 구조: 이슈 소제목 3개 + 향후 전망 + 참고 기사, 그리고 향후 전망 하위 매매/전월세
  h2=$(grep -c '^## ' "$f" || true)
  issues=$(( h2 - 2 ))   # 향후 전망 / 참고 기사 제외
  printf '  ④ 이슈 소제목            : %s개  ' "$issues"
  if [[ "$issues" -ne 3 ]]; then echo "❌ FAIL (3개여야 한다)"; fail=1; else echo "✅ OK"; fi

  for h in '## 향후 전망' '### 매매' '### 전월세' '## 참고 기사'; do
    printf '  ⑤ %-12s          : ' "$h"
    if grep -qF "$h" "$f"; then echo "✅ 있음"; else echo "❌ 없음"; fail=1; fi
  done

  # 금지 소제목 — "요약본/상세내용" 라벨은 넣지 않는다
  printf '  ⑥ 금지 라벨(요약본/상세내용): '
  if grep -qE '^#{2,4} *(요약본|상세내용|이슈 요약|상세 정리|시장 영향 분석)' "$f"; then
    echo "❌ FAIL (양식상 제거 대상)"; fail=1
  else echo "✅ 없음"; fi

  echo
  if [[ "$fail" -eq 0 ]]; then echo "  ✅ 최종: 통과"; else echo "  ❌ 최종: 미통과 — 수정 필요"; fi
  exit "$fail"
fi

# ── --part: 조립 전 파트 파일 검사 (이슈 섹션 250~400자 / outlook 700~1,100자) ──
# 기본 모드의 임계값은 "통합 보고서 1편" 기준이라 파트 파일에 쓰면 오탐이 난다.
# 파트를 검사할 때는 반드시 이 모드를 쓴다.
if [[ "${1:-}" == "--part" ]]; then
  shift
  [[ $# -gt 0 ]] || { echo "사용법: bash scripts/count-chars.sh --part <파트파일> [...]" >&2; exit 2; }
  for f in "$@"; do
    n=$(count_file "$f") || continue
    if [[ "$(basename "$f")" == "outlook.md" ]]; then
      lo=700;  hi=1100; kind="향후 전망"
    else
      lo=250;  hi=400;  kind="이슈 섹션"
    fi
    status="OK"
    if   [[ "$n" -lt "$lo" ]]; then status="WARN(${kind} 목표 ${lo}자 미달)"
    elif [[ "$n" -gt "$hi" ]]; then status="WARN(${kind} 목표 ${hi}자 초과)"
    fi
    printf '%s\t%s자\t[%s %s~%s]\t%s\n' "$f" "$n" "$kind" "$lo" "$hi" "$status"
  done
  exit 0
fi

# ── --section: 섹션 비중만 ──
if [[ "${1:-}" == "--section" ]]; then
  shift
  start="$1"; end="$2"; shift 2
  for f in "$@"; do
    total=$(count_file "$f") || continue
    sec=$(count_section "$f" "$start" "$end")
    pct=0; [[ "$total" -gt 0 ]] && pct=$(( sec * 100 / total ))
    status="OK"
    [[ "$pct" -lt "$MIN_OUTLOOK_PCT" ]] && status="FAIL(${MIN_OUTLOOK_PCT}% 미만)"
    printf '%s\n  전체(공백제외): %s자\n  [%s] 섹션: %s자 (%s%%) %s\n' \
      "$f" "$total" "$start" "$sec" "$pct" "$status"
  done
  exit 0
fi

# ── 기본: 글자수만 ──
if [[ $# -eq 0 ]]; then
  echo "사용법: bash scripts/count-chars.sh [--report|--section] <파일경로> [...]" >&2
  exit 2
fi

for f in "$@"; do
  n=$(count_file "$f") || continue
  status="OK"
  if   [[ "$n" -lt "$MIN_TOTAL" ]]; then status="FAIL(절대 최소선 ${MIN_TOTAL}자 미달)"
  elif [[ "$n" -lt "$TARGET_LO" ]]; then status="WARN(목표 ${TARGET_LO}자 미달)"
  elif [[ "$n" -gt "$TARGET_HI" ]]; then status="WARN(목표 ${TARGET_HI}자 초과)"
  fi
  printf '%s\t%s자\t%s\n' "$f" "$n" "$status"
done
