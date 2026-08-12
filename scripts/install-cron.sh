#!/usr/bin/env bash
# install-cron.sh — 매주 수요일 09:00 자동 실행 crontab 엔트리 등록
#
#   0 9 * * 3   →  매주 수요일 오전 9시
#
# 이 환경은 Linux 이므로 Claude Code Scheduled Tasks(~/.claude/scheduled-tasks/) 대신
# crontab 경로를 사용한다. (macOS/Windows 라면 Scheduled Tasks 등록도 가능)
#
# 사용법:
#   bash scripts/install-cron.sh          # 등록
#   bash scripts/install-cron.sh --remove # 해제
#   bash scripts/install-cron.sh --show   # 현재 등록 상태 확인

set -uo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
MARKER="# weekly-realestate-blog"
ENTRY="0 9 * * 3 cd $REPO_ROOT && /usr/bin/env bash scripts/run-weekly.sh >> logs/cron.log 2>&1 $MARKER"

if ! command -v crontab >/dev/null 2>&1; then
  echo "❌ crontab 명령을 찾을 수 없다. 이 환경에서는 cron 등록이 불가하다."
  echo "   대안: Claude Code Routine(매주 수요일 09시)으로 등록하거나,"
  echo "        상시 구동 머신에서 이 스크립트를 실행하라."
  exit 1
fi

case "${1:-install}" in
  --show)
    echo "── 현재 crontab ──"
    crontab -l 2>/dev/null || echo "(비어 있음)"
    exit 0
    ;;
  --remove)
    crontab -l 2>/dev/null | grep -v -F "$MARKER" | crontab - 2>/dev/null
    echo "✅ weekly-realestate cron 엔트리를 제거했다."
    crontab -l 2>/dev/null
    exit 0
    ;;
esac

# 기존 엔트리 제거 후 재등록 (멱등)
{
  crontab -l 2>/dev/null | grep -v -F "$MARKER"
  echo "$ENTRY"
} | crontab - 2>/dev/null

RC=$?
if [[ $RC -ne 0 ]]; then
  echo "❌ crontab 등록에 실패했다 (rc=$RC). cron 데몬이 없는 컨테이너일 수 있다."
  echo "   대안: Claude Code Routine(매주 수요일 09시) 병행 등록을 사용하라."
  exit 1
fi

echo "✅ 등록 완료 — 매주 수요일 09:00 실행"
echo
echo "── 현재 crontab ──"
crontab -l 2>/dev/null | grep -F "$MARKER" || crontab -l 2>/dev/null
echo
echo "로그: $REPO_ROOT/logs/cron.log , $REPO_ROOT/logs/weekly-YYYY-MM-DD.log"
