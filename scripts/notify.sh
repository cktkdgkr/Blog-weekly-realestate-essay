#!/usr/bin/env bash
# notify.sh — 주간 부동산 블로그 파이프라인 알림 발송
#
# 알림 수단: 터미널 로그 + 파일 (사용자 선택)
#   - stdout 으로 출력 (cron 실행 시 MAILTO/리다이렉트로 수집 가능)
#   - logs/weekly-YYYY-MM-DD.log 에 append 기록
#   - logs/latest.log 에 최신 알림 사본 유지
#
# 사용법:
#   bash scripts/notify.sh OK   <YYYY-MM-DD>
#   bash scripts/notify.sh FAIL <YYYY-MM-DD> "실패 사유"
#
# 알림 본문에는 오늘 날짜 / 통합 보고서 글자수 / 향후 전망 비중 / 이슈 3건 제목 / 파일 경로가 포함된다.
# 실행 실패 시에도 실패 사유가 담긴 알림이 발송된다.

set -uo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$REPO_ROOT" || exit 1

STATUS="${1:-OK}"
DAY="${2:-$(date '+%Y-%m-%d')}"
REASON="${3:-}"

POST_DIR="posts/$DAY"
SUMMARY="$POST_DIR/SUMMARY.md"
LOG_DIR="logs"
LOG_FILE="$LOG_DIR/weekly-$DAY.log"
LATEST="$LOG_DIR/latest.log"

mkdir -p "$LOG_DIR"

NOW="$(date '+%Y-%m-%d %A %H:%M:%S %Z')"

# 공백 제외 글자수
# ⚠ LANG이 빈 환경의 `wc -m` 은 바이트를 세므로 한글이 3배로 과대 계상된다.
#    python3 로 문자를 세고, 없으면 LC_ALL=C.UTF-8 을 강제한다.
count_stream() {
  if command -v python3 >/dev/null 2>&1; then
    python3 -c 'import sys,re; print(len(re.sub(r"\s","",sys.stdin.read())))'
  else
    LC_ALL=C.UTF-8 tr -d '[:space:]' | LC_ALL=C.UTF-8 wc -m | tr -d ' '
  fi
}

count_chars() {
  [[ -f "$1" ]] && count_stream < "$1" || echo 0
}

# 글 제목 = 첫 번째 '# ' 헤딩
post_title() {
  [[ -f "$1" ]] && sed -n 's/^# \(.*\)/\1/p' "$1" | head -1 || echo "(제목 없음)"
}

build_body() {
  echo "════════════════════════════════════════════════════════"
  if [[ "$STATUS" == "OK" ]]; then
    echo "✅ 주간 부동산 이슈 블로그 — 실행 완료"
  else
    echo "❌ 주간 부동산 이슈 블로그 — 실행 실패"
  fi
  echo "════════════════════════════════════════════════════════"
  echo "실행 시각 : $NOW"
  echo "대상 주차 : $DAY"
  echo "저장소    : $REPO_ROOT"
  echo

  if [[ "$STATUS" != "OK" ]]; then
    echo "── 실패 사유 ───────────────────────────────────────────"
    echo "${REASON:-(사유 미기재)}"
    echo
    echo "── 진행 상황 ───────────────────────────────────────────"
    if [[ -d "$POST_DIR" ]]; then
      echo "생성된 파일:"
      find "$POST_DIR" -type f -name '*.md' 2>/dev/null | sort | sed 's/^/  - /'
    else
      echo "  (posts/$DAY 디렉터리가 생성되지 않음)"
    fi
    echo
    echo "확인: $LOG_FILE"
    echo "════════════════════════════════════════════════════════"
    return
  fi

  # ── 성공 알림 본문 ──
  local REPORT="$POST_DIR/report-$DAY.md"
  echo "── 통합 보고서 ────────────────────────────────────────"
  if [[ -f "$REPORT" ]]; then
    local total outlook pct
    total="$(count_chars "$REPORT")"
    outlook="$(awk '/^## *향후 전망/,/^## *참고 기사/' "$REPORT" | count_stream)"
    pct=0
    [[ "$total" -gt 0 ]] && pct=$(( outlook * 100 / total ))
    echo "  경로               : $REPORT"
    echo "  글자수(공백 제외)  : ${total}자"
    echo "  향후 전망 비중     : ${outlook}자 (${pct}%)"
    echo
    echo "  다룬 이슈 3건:"
    grep '^## ' "$REPORT" | grep -vE '^## *(향후 전망|참고 기사)' \
      | sed 's/^## /    - /'
  else
    echo "  ⚠ 통합 보고서를 찾지 못했다 ($REPORT)"
  fi
  echo

  echo "── 리서치 노트 ────────────────────────────────────────"
  if [[ -d "$POST_DIR/research" ]]; then
    find "$POST_DIR/research" -name '*.md' 2>/dev/null | sort | sed 's/^/  - /'
  else
    echo "  (없음)"
  fi
  echo

  echo "── 요약 리포트 ────────────────────────────────────────"
  if [[ -f "$SUMMARY" ]]; then
    echo "  $SUMMARY"
  else
    echo "  ⚠ SUMMARY.md 없음"
  fi
  echo
  echo "로그: $LOG_FILE"
  echo "════════════════════════════════════════════════════════"
}

BODY="$(build_body)"

# 1) 터미널 출력
echo "$BODY"

# 2) 파일 기록 (append)
{
  echo
  echo "########## NOTIFY $NOW ($STATUS) ##########"
  echo "$BODY"
} >> "$LOG_FILE"

# 3) 최신 알림 사본
printf '%s\n' "$BODY" > "$LATEST"

# 4) 영구 보관용 알림 사본 — 주차 산출물 옆에 저장한다.
#    logs/ 는 claude -p 전체 트랜스크립트가 쌓여 용량이 커서 .gitignore 대상이다.
#    자동 실행은 컨테이너가 사라지므로, 커밋되는 이 파일이 사용자가 나중에 확인할 수 있는
#    유일한 영구 알림 기록이다. (파이프라인이 posts/$DAY 를 커밋·푸시할 때 함께 올라간다)
if [[ -d "$POST_DIR" ]]; then
  printf '%s\n' "$BODY" > "$POST_DIR/NOTIFY.txt"
fi

[[ "$STATUS" == "OK" ]] && exit 0 || exit 1
