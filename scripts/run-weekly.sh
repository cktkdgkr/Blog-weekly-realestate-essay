#!/usr/bin/env bash
# run-weekly.sh — 매주 수요일 오전 9시 cron 진입점
#
# claude -p 헤드리스 모드로 /weekly-realestate 파이프라인을 실행하고,
# 성공/실패 어느 쪽이든 scripts/notify.sh 로 알림을 발송한다.
#
# crontab 등록: bash scripts/install-cron.sh
#   → 0 9 * * 3  (매주 수요일 09:00)

set -uo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$REPO_ROOT" || exit 1

# ── 절대 규칙 1: 날짜는 추측하지 않고 date 로 확인한다 ──
TODAY="$(date '+%Y-%m-%d')"
DOW="$(date '+%A')"

mkdir -p logs "posts/$TODAY/research"
RUN_LOG="logs/weekly-$TODAY.log"

{
  echo "########## RUN $(date '+%Y-%m-%d %H:%M:%S %Z') ##########"
  echo "TODAY=$TODAY ($DOW)"
  echo "REPO=$REPO_ROOT"
} >> "$RUN_LOG"

# cron 환경은 PATH가 빈약하다. 흔한 설치 경로를 보강한다.
export PATH="$HOME/.local/bin:$HOME/.claude/local:$HOME/bin:/usr/local/bin:/usr/bin:/bin:$PATH"
[[ -s "$HOME/.nvm/nvm.sh" ]] && . "$HOME/.nvm/nvm.sh" >/dev/null 2>&1

if ! command -v claude >/dev/null 2>&1; then
  MSG="claude CLI를 PATH에서 찾지 못했다. PATH=$PATH"
  echo "$MSG" >> "$RUN_LOG"
  bash scripts/notify.sh FAIL "$TODAY" "$MSG"
  exit 1
fi

PROMPT='/weekly-realestate

반드시 지킬 것:
1. 시작 전 date "+%Y-%m-%d %A" 를 실행해 오늘 날짜와 요일을 확인한다. 추측 금지.
2. 미루기 금지. 같은 실행 안에서 글 3편을 모두 완성한다. 승인을 기다리며 멈추지 않는다.
3. 실제로 읽은 기사에 근거해서만 작성한다. 지어내지 않는다.
4. 기사 원문을 복사하지 않는다. 자기 표현으로 재작성한다.

완료 후 posts/<오늘날짜>/SUMMARY.md 까지 작성하고 종료한다.'

echo ">>> claude -p 실행 시작 $(date '+%H:%M:%S')" >> "$RUN_LOG"

set +e
claude -p "$PROMPT" \
  --permission-mode bypassPermissions \
  --allowedTools 'Bash,Read,Write,Edit,Glob,Grep,WebFetch,WebSearch,Task' \
  >> "$RUN_LOG" 2>&1
RC=$?
set -e

echo ">>> claude -p 종료 (rc=$RC) $(date '+%H:%M:%S')" >> "$RUN_LOG"

# ── 산출물 실검증: exit code만 믿지 않는다 ──
REPORT="posts/$TODAY/report-$TODAY.md"

if [[ "$RC" -ne 0 ]]; then
  bash scripts/notify.sh FAIL "$TODAY" "claude -p 실행이 rc=$RC 로 종료됐다. 상세 로그: $RUN_LOG"
  exit 1
fi

if [[ ! -f "$REPORT" ]]; then
  bash scripts/notify.sh FAIL "$TODAY" "파이프라인은 정상 종료했으나 통합 보고서($REPORT)가 생성되지 않았다. 상세 로그: $RUN_LOG"
  exit 1
fi

if [[ ! -f "posts/$TODAY/SUMMARY.md" ]]; then
  bash scripts/notify.sh FAIL "$TODAY" "보고서는 생성됐으나 SUMMARY.md가 없다. 상세 로그: $RUN_LOG"
  exit 1
fi

# 보고서 검수기 통과 여부 실검증 (글자수 / 향후 전망 비중 / 경어체 / 구조 / 금지 라벨)
# ⚠ set -e 가 켜져 있으므로 반드시 `if !` 로 감싼다.
#    `CHECK="$(...)"` 를 그냥 쓰면 검수 실패 시 실패 알림을 보내기 전에 스크립트가 죽는다.
if ! CHECK="$(bash scripts/count-chars.sh --report "$REPORT" 2>&1)"; then
  bash scripts/notify.sh FAIL "$TODAY" "통합 보고서가 검수 기준을 통과하지 못했다:
$CHECK
상세 로그: $RUN_LOG"
  exit 1
fi
echo "$CHECK" >> "$RUN_LOG"

bash scripts/notify.sh OK "$TODAY"
exit 0
