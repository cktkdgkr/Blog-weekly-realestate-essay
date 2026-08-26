#!/usr/bin/env bash
# assemble-report.sh — parts/ 의 파트 파일들을 통합 보고서 1편으로 조립한다.
#
# 사용법:
#   bash scripts/assemble-report.sh <YYYY-MM-DD> [표시할날짜] [수집시작일]
#
#   예) bash scripts/assemble-report.sh 2026-08-26
#       bash scripts/assemble-report.sh 2026-08-18 2026-08-20 2026-08-12
#
# 입력:
#   posts/<날짜>/parts/{슬러그}.md   이슈 섹션 (## 제목 + 요약 문단 + 상세 문단)
#   posts/<날짜>/parts/outlook.md    향후 전망 (## 향후 전망 + ### 매매 + ### 전월세)
#   posts/<날짜>/research/{슬러그}.md 참고 기사 링크 출처 (노트에 있는 링크만 사용)
#
# 출력:
#   posts/<날짜>/report-<날짜>.md
#
# 이슈 섹션의 순서는 research/topics.md 의 주제 순서를 따른다.
# 참고 기사는 주제당 3건씩, 리서치 노트의 "참고 기사" 목록에서만 가져온다(링크 날조 방지).

set -uo pipefail

DAY="${1:?사용법: bash scripts/assemble-report.sh <YYYY-MM-DD> [표시날짜] [수집시작일]}"
SHOW="${2:-$DAY}"
FROM="${3:-}"

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$REPO_ROOT" || exit 1

export DAY SHOW FROM

python3 - <<'PYEOF'
import os, re, sys, pathlib, datetime

day  = os.environ['DAY']
show = os.environ['SHOW']
frm  = os.environ.get('FROM') or ''

base = pathlib.Path('posts') / day
parts_dir, research_dir = base / 'parts', base / 'research'
for d in (parts_dir, research_dir):
    if not d.is_dir():
        print('ERROR: 디렉터리 없음: %s' % d, file=sys.stderr); sys.exit(1)

# 수집 시작일: 미지정이면 표시날짜 기준 최근 7일
if not frm:
    d0 = datetime.date.fromisoformat(show) - datetime.timedelta(days=6)
    frm = d0.isoformat()

WD = ['월', '화', '수', '목', '금', '토', '일']
dow = WD[datetime.date.fromisoformat(show).weekday()]

# ── 이슈 순서는 topics.md 의 주제 등장 순서를 따른다 ──
slugs = []
tf = research_dir / 'topics.md'
if tf.is_file():
    for m in re.finditer(r'\*\*슬러그\*\*\s*:\s*`?([a-z0-9\-]+)`?', tf.read_text(encoding='utf-8')):
        if m.group(1) not in slugs:
            slugs.append(m.group(1))
# topics.md 로 못 정하면 parts/ 파일명 순
slugs = [s for s in slugs if (parts_dir / ('%s.md' % s)).is_file()]
for p in sorted(parts_dir.glob('*.md')):
    if p.stem != 'outlook' and p.stem not in slugs:
        slugs.append(p.stem)

if not slugs:
    print('ERROR: parts/ 에 이슈 섹션 파일이 없다', file=sys.stderr); sys.exit(1)

outlook_f = parts_dir / 'outlook.md'
if not outlook_f.is_file():
    print('ERROR: parts/outlook.md 가 없다 (향후 전망 파트)', file=sys.stderr); sys.exit(1)


def clean(p):
    """파트 본문을 읽어 정리한다. 잘못 삽입된 태그·코드펜스를 제거한다."""
    t = p.read_text(encoding='utf-8')
    t = re.sub(r'</?(content|document|parameter)[^>]*>', '', t)
    t = re.sub(r'^\s*```(?:markdown)?\s*\n', '', t)
    t = re.sub(r'\n```\s*$', '', t)
    return t.strip()


def refs(slug, limit=3):
    """리서치 노트의 '참고 기사' 목록에서만 링크를 뽑는다. 링크를 지어내지 않는다."""
    f = research_dir / ('%s.md' % slug)
    if not f.is_file():
        return []
    t = f.read_text(encoding='utf-8')
    m = re.search(r'##+ *참고 기사[^\n]*\n(.*?)(?=\n##? |\Z)', t, re.S)
    seg = m.group(1) if m else t
    out, seen = [], set()
    for title, url in re.findall(
            r'\[([^\]]+)\]\((https://n\.news\.naver\.com/mnews/article/\d+/\d+)\)', seg):
        if url in seen:
            continue
        seen.add(url)
        tail = seg.split(url, 1)[1][:80]
        mm = re.match(r'\)\s*[—-]\s*([^,\n]+),\s*(\d{4}-\d{2}-\d{2})', tail)
        press, date = (mm.group(1).strip(), mm.group(2)) if mm else ('', '')
        title = re.sub(r'\[[^\]]*\]$', '', title.strip()).strip()
        if len(title) > 34:
            title = title[:33].rstrip() + '…'
        out.append((title, url, press, date))
        if len(out) >= limit:
            break
    return out


def label(slug):
    """참고 기사 묶음의 소제목: 해당 파트의 ## 제목을 짧게 줄여 쓴다.

    이 라벨도 보고서 글자수에 포함되므로 길게 쓰지 않는다.
    쉼표·구분자 앞에서 끊고, 그래도 길면 18자에서 자른다.
    """
    t = clean(parts_dir / ('%s.md' % slug))
    m = re.search(r'^##\s+(.+)$', t, re.M)
    if not m:
        return slug
    s = m.group(1).strip()
    s = re.split(r'\s*[,·—-]\s*', s)[0]          # 첫 구절만
    s = re.sub(r'\s*(두고|둘러싼).*$', '', s)      # "~를 두고 …" 뒤 절단
    if len(s) > 18:
        s = s[:18].rstrip()
    return s


body = [clean(parts_dir / ('%s.md' % s)) for s in slugs]

ref_lines, n = [], 0
for s in slugs:
    rs = refs(s)
    if not rs:
        continue
    ref_lines.append('\n**%s**' % label(s))
    for title, url, press, date in rs:
        n += 1
        meta = ' — %s, %s' % (press, date) if press else ''
        ref_lines.append('%d. [%s](%s)%s' % (n, title, url, meta))

report = ('# 주간 부동산 이슈 통합 보고서\n\n'
          '> %s (%s) · 수집 기간 %s ~ %s\n\n' % (show, dow, frm, show)
          + '\n\n'.join(body) + '\n\n' + clean(outlook_f)
          + '\n\n## 참고 기사\n' + '\n'.join(ref_lines) + '\n')

out = base / ('report-%s.md' % day)
out.write_text(report, encoding='utf-8')
print('조립 완료: %s' % out)
print('  이슈 섹션 %d개: %s' % (len(slugs), ', '.join(slugs)))
print('  참고 기사 %d건' % n)
if n == 0:
    print('  ⚠ 참고 기사가 0건이다 — 리서치 노트의 "참고 기사" 절을 확인해라', file=sys.stderr)
PYEOF
