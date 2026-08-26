#!/usr/bin/env bash
# fetch-articles.sh — topics.md 의 기사 링크를 주제별로 내려받아 본문 텍스트로 저장한다.
#
# 왜 필요한가:
#   일부 실행 환경에서는 WebFetch 가 네이버 도메인(fin.land.naver.com, n.news.naver.com)을
#   가져오지 못한다. 그 경우 news-researcher(Read 보유)가 읽을 수 있도록
#   curl 로 기사 원문을 미리 받아 로컬 텍스트로 캐시한다.
#   → 절대 규칙 3(근거 없는 서술 금지)을 지키면서도 파이프라인이 멈추지 않게 하는 장치다.
#
# 사용법:
#   bash scripts/fetch-articles.sh posts/YYYY-MM-DD/research/topics.md posts/YYYY-MM-DD/research/raw
#
# 출력:
#   <outdir>/{슬러그}/NN-{언론사ID}-{기사ID}.txt   (제목/날짜/언론사/링크 헤더 + 본문)
#   <outdir>/{슬러그}/_index.md                    (해당 주제 기사 목록 + 수집 성공/실패)

set -uo pipefail

TOPICS="${1:?사용법: bash scripts/fetch-articles.sh <topics.md> <outdir>}"
OUTDIR="${2:?사용법: bash scripts/fetch-articles.sh <topics.md> <outdir>}"

[[ -f "$TOPICS" ]] || { echo "ERROR: topics.md 없음: $TOPICS" >&2; exit 1; }
mkdir -p "$OUTDIR"

CACERT="/root/.ccr/ca-bundle.crt"
[[ -f "$CACERT" ]] || CACERT=""

export TOPICS OUTDIR CACERT

python3 - <<'PYEOF'
import os, re, html, subprocess, sys, pathlib

topics = os.environ['TOPICS']
outdir = pathlib.Path(os.environ['OUTDIR'])
cacert = os.environ.get('CACERT', '')

UA = ('Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/537.36 '
      '(KHTML, like Gecko) Chrome/124.0.0.0 Safari/537.36')

src = open(topics, encoding='utf-8').read()

# topics.md 를 "## 주제 N:" 단위로 쪼개고 각 블록의 슬러그와 기사 링크를 뽑는다
# "## 주제 N: 이름" 이 표준 형식이지만, 헤딩 문구가 달라도
# **슬러그** 가 들어 있는 ## 블록이면 주제로 인식한다(형식 변형 내성).
blocks = re.split(r'\n(?=## )', src)
topics_found = []
for b in blocks:
    bs = b.strip()
    if not bs.startswith('## '):
        continue
    m = re.search(r'\*\*슬러그\*\*\s*:\s*`?([a-z0-9\-]+)`?', b)
    if not m:
        continue
    slug = m.group(1)
    head = bs.splitlines()[0][3:].strip()
    mm = re.match(r'주제\s*\d+\s*:\s*(.+)', head)
    name = mm.group(1).strip() if mm else head
    # [제목](링크) — 매체, 날짜
    items = re.findall(
        r'\[([^\]]+)\]\((https://n\.news\.naver\.com/mnews/article/(\d+)/(\d+))\)\s*(?:—|-)?\s*([^,\n]*),?\s*(\d{4}-\d{2}-\d{2})?',
        b)
    seen, arts = set(), []
    for title, url, press_id, art_id, press, date in items:
        if url in seen:
            continue
        seen.add(url)
        arts.append(dict(title=title.strip(), url=url, press_id=press_id,
                         art_id=art_id, press=press.strip(), date=(date or '').strip()))
    topics_found.append((slug, name, arts))

if not topics_found:
    print("ERROR: topics.md 에서 주제/링크를 파싱하지 못했다", file=sys.stderr)
    sys.exit(1)


def strip_tags(s):
    s = re.sub(r'<(script|style)\b.*?</\1>', '', s, flags=re.S | re.I)
    s = re.sub(r'<br\s*/?>', '\n', s, flags=re.I)
    s = re.sub(r'</(p|div|h\d)>', '\n', s, flags=re.I)
    s = re.sub(r'<[^>]+>', '', s)
    s = html.unescape(s)
    return '\n'.join(l.strip() for l in s.split('\n') if l.strip())


def fetch(url):
    cmd = ['curl', '-sSL', '--max-time', '35', '-A', UA,
           '-H', 'Accept-Language: ko-KR,ko;q=0.9']
    if cacert:
        cmd += ['--cacert', cacert]
    cmd.append(url)
    try:
        r = subprocess.run(cmd, capture_output=True, timeout=60)
        if r.returncode != 0:
            return None, f'curl rc={r.returncode}'
        return r.stdout.decode('utf-8', 'replace'), None
    except subprocess.TimeoutExpired:
        return None, 'timeout'


def parse_article(h):
    t = re.search(r'<h2[^>]*media_end_head_headline[^>]*>(.*?)</h2>', h, re.S)
    title = strip_tags(t.group(1)) if t else ''
    d = re.search(r'data-date-time="([^"]+)"', h)
    date = d.group(1) if d else ''
    p = re.search(r'<meta property="og:article:author" content="([^"]*)"', h)
    press = p.group(1) if p else ''
    b = re.search(r'id="dic_area"[^>]*>(.*?)</article>', h, re.S)
    body = strip_tags(b.group(1)) if b else ''
    return title, date, press, body


total_ok = total_fail = 0
for slug, name, arts in topics_found:
    tdir = outdir / slug
    tdir.mkdir(parents=True, exist_ok=True)
    index = [f'# {name}', '', f'- 슬러그: {slug}', f'- 기사 수: {len(arts)}', '']
    ok = fail = 0
    for i, a in enumerate(arts, 1):
        h, err = fetch(a['url'])
        fn = tdir / f"{i:02d}-{a['press_id']}-{a['art_id']}.txt"
        if h is None:
            index.append(f"{i:02d}. ❌ 수집 실패({err}) — [{a['title']}]({a['url']})")
            fail += 1
            continue
        title, date, press, body = parse_article(h)
        if len(body) < 100:
            index.append(f"{i:02d}. ❌ 본문 추출 실패 — [{a['title']}]({a['url']})")
            fail += 1
            continue
        title = title or a['title']
        date = date or a['date']
        press = press or a['press']
        fn.write_text(
            f"제목: {title}\n언론사: {press}\n보도시각: {date}\n원문링크: {a['url']}\n"
            f"{'-' * 60}\n{body}\n", encoding='utf-8')
        index.append(f"{i:02d}. ✅ `{fn.name}` — [{title}]({a['url']}) / {press} / {date}")
        ok += 1
    index.insert(4, f'- 수집 성공 {ok}건 / 실패 {fail}건\n')
    (tdir / '_index.md').write_text('\n'.join(index) + '\n', encoding='utf-8')
    print(f"[{slug}] 성공 {ok} / 실패 {fail}  → {tdir}")
    total_ok += ok
    total_fail += fail

print(f"\n합계: 성공 {total_ok}건, 실패 {total_fail}건")
sys.exit(0 if total_ok > 0 else 1)
PYEOF
