# CLAUDE.md — 주간 부동산 이슈 블로그 자동화 하니스

## ⛔ 절대 규칙 (ABSOLUTE RULES — 최우선, 예외 없음)

이 4개 규칙은 이 저장소의 모든 작업, 모든 서브에이전트, 모든 슬래시 커맨드에 예외 없이 적용된다.
서브에이전트 프롬프트에도 이 4개 규칙이 그대로 복사되어 들어가 있다.

### 1. 날짜 확인 우선
어떤 작업이든 시작하기 전 **반드시** Bash로 다음을 실행해 오늘 날짜와 요일을 확인한다.

```bash
date "+%Y-%m-%d %A"
```

확인한 날짜를 기준으로 "이번 주"(월요일~오늘)를 계산한다.
**기억이나 추측으로 날짜를 판단하는 것을 금지한다.** 학습 데이터의 시점, 대화 맥락의 인상,
"아마 오늘은…" 같은 추정은 전부 금지다. `date` 명령의 출력만이 유일한 근거다.

### 2. 미루기 절대 금지
"다음에 하겠다", "이후 단계에서 진행하겠다", "원하시면 작성해드리겠다", "준비가 되면 실행하겠다"
같은 **유예 발언을 금지한다.** 계획을 세웠으면 같은 세션 안에서 끝까지 실행해 **통합 보고서를 완성한다.**
중간에 사용자 승인을 기다리며 멈추지 않는다. 계획 출력은 산출물이 아니다. 파일이 산출물이다.

### 3. 근거 없는 서술 금지
**실제로 읽은 기사에 근거해서만 작성한다.** 기사 원문을 못 읽었으면 다른 기사로 대체하고,
**절대 지어내지 않는다.** 수치·날짜·발표 주체·정책명은 모두 실제 읽은 출처에서 온 것이어야 한다.
확인되지 않은 숫자를 "대략", "약" 으로 포장해 넣는 것도 금지다. 근거가 없으면 그 문장을 쓰지 않는다.

### 4. 저작권 준수
**기사 원문을 그대로 복사하지 않는다.** 모두 자기 표현으로 재작성하고,
인용이 꼭 필요하면 짧게(1~2문장) 하고 출처를 남긴다. 기사 전문 전재, 문단 단위 복붙은 금지다.

---

## 파이프라인 개요

슬래시 커맨드 `/weekly-realestate` 하나가 전체 파이프라인을 구동한다.

```
/weekly-realestate
  │
  ├─ 0. date 실행 → 오늘 날짜·요일 확인 → posts/YYYY-MM-DD/ 생성
  │
  ├─ 1. issue-scout        (1개)   네이버 부동산 뉴스에서 최근 7일 기사 40건+ 수집
  │                                → 이번 주 최대 이슈 주제 3개 선정
  │                                → posts/YYYY-MM-DD/research/topics.md
  │
  ├─ 2. news-researcher    (3개 병렬)  주제별 기사 정독 → 사실관계 정리
  │                                → posts/YYYY-MM-DD/research/{슬러그}.md
  │
  ├─ 3. blog-writer        (4개)   모드A 이슈 섹션 3개 (병렬)
  │                                → posts/YYYY-MM-DD/parts/{슬러그}.md
  │                                모드B 향후 전망 1개 (노트 3개 통합)
  │                                → posts/YYYY-MM-DD/parts/outlook.md
  │
  ├─ 3.5 보고서 조립               → posts/YYYY-MM-DD/report-YYYY-MM-DD.md
  │
  ├─ 4. editor-reviewer    (1개)   통합 보고서 검수 → 기준 미달이면 직접 수정
  │                                (count-chars.sh --report 가 통과할 때까지 반복)
  │
  ├─ 5. SUMMARY.md 작성    posts/YYYY-MM-DD/SUMMARY.md
  │
  └─ 6. scripts/notify.sh 실행 → 알림 발송
```

## 디렉터리 구조

```
.claude/agents/           서브에이전트 4종 (issue-scout, news-researcher, blog-writer, editor-reviewer)
.claude/commands/         슬래시 커맨드 (/weekly-realestate)
CLAUDE.md                 절대 규칙 + 파이프라인 개요 (이 파일)
posts/YYYY-MM-DD/         주차별 산출물
  ├─ research/topics.md     주제 3개 선정 결과 + 근거 + 기사 링크
  ├─ research/raw/{슬러그}/ 기사 원문 캐시 (WebFetch가 막힌 환경용, fetch-articles.sh가 생성)
  ├─ research/{슬러그}.md    주제별 리서치 노트
  ├─ parts/{슬러그}.md       이슈 섹션 3개 (조립 전 파트)
  ├─ parts/outlook.md       향후 전망 파트 (조립 전)
  ├─ report-YYYY-MM-DD.md   ★ 최종 산출물 — 통합 보고서
  ├─ SUMMARY.md             날짜·이슈·글자수·경로 요약
  └─ NOTIFY.txt             알림 본문 영구 사본 (커밋되어 남는다)
scripts/run-weekly.sh     헤드리스 주간 실행 스크립트 (cron 진입점)
scripts/notify.sh         알림 발송 스크립트
scripts/count-chars.sh    공백 제외 글자수 카운터
scripts/fetch-articles.sh 기사 원문 curl 캐시 (WebFetch가 네이버를 막는 환경용)
scripts/assemble-report.sh parts/ → 통합 보고서 조립 (참고 기사는 리서치 노트 링크만 사용)
scripts/install-cron.sh   crontab 등록/해제
logs/                     실행 로그 (weekly-YYYY-MM-DD.log)
```

## 소스 접근성 (2026-08-12 실측)

| 소스 | curl | WebFetch |
|---|---|---|
| `fin.land.naver.com/news?type=list` (사양상 1차 소스) | ❌ TLS 후 무응답 타임아웃 | ❌ unable to fetch |
| `fin.land.naver.com/front-api/v1/news/list` | ❌ 타임아웃 | — |
| `news.naver.com/breakingnews/section/101/260?date=YYYYMMDD` | ✅ 200 | — |
| `land.naver.com/news/breaking.naver` | ✅ 200 | — |
| `n.news.naver.com/mnews/article/{언론사}/{기사}` | ✅ 200, 본문 추출 가능 | ❌ unable to fetch |

- 1차 소스는 사양대로 `fin.land.naver.com` 을 유지한다. 다른 환경에서는 정상 동작할 수 있다.
- 이 환경에서는 위 대체 경로로 자동 전환한다. curl에는 `--cacert /root/.ccr/ca-bundle.crt` 와
  브라우저 User-Agent가 필요하다.
- WebFetch가 막히면 `scripts/fetch-articles.sh` 로 기사 원문을 로컬 캐시해 news-researcher가
  Read로 정독한다. **접근 실패를 이유로 내용을 지어내는 것은 절대 규칙 3 위반이다.**

## 보고서 양식 (blog-writer / editor-reviewer 공통) — 2026-08-26 개정

주차당 **글 3편이 아니라 통합 보고서 1편**을 만든다.

```markdown
# 주간 부동산 이슈 통합 보고서

> YYYY-MM-DD (요일) · 수집 기간 YYYY-MM-DD ~ YYYY-MM-DD

## {이슈 1 제목}
{요약 문단}
{상세 문단}

## {이슈 2 제목}
## {이슈 3 제목}

## 향후 전망
### 매매
{줄글}
### 전월세
{줄글}

## 참고 기사
```

| 항목 | 기준 |
|---|---|
| 문체 | **"~이다" 체(평서형 종결)로 통일.** "~습니다", "~해요", "~합니다" 금지 |
| 독자 | **부동산 초보 투자자.** 전문용어는 짧게 풀어 쓰고, 어려운 표현 대신 쉬운 말을 쓴다 |
| 구조 | 이슈 3개 제목이 각각 **소제목(`##`)**, 그 아래 **요약 문단 + 상세 문단이 라벨 없이** 이어짐 |
| 금지 라벨 | **"요약본", "상세내용", "이슈 요약", "상세 정리", "시장 영향 분석" 소제목 금지** |
| 이슈 섹션 | "무슨 일이 있었나"까지만. **전망·시장 영향 분석을 이슈별로 쓰지 않는다** |
| 이슈 섹션 서술 | **요점만.** 배경 설명·경과 나열·부연을 빼고 핵심만 남긴다 |
| 수치 사용 | **꼭 필요한 것만.** 이슈 섹션당 핵심 숫자 2~3개 이내. 나열식 통계 금지 |
| 향후 전망 | 말미 한 곳에서 **3개 이슈를 통합했을 때** 서울 아파트 매매·전세에 예상되는 영향을 다룸 |
| 향후 전망 형식 | `### 매매` / `### 전월세` 두 축, **줄글(산문)**. 불릿·표·볼드 라벨 나열 금지 |
| 향후 전망 가독성 | **한 문단에 한 이야기.** 문장 짧게, 조건 겹치기 금지, 결론 먼저·이유 뒤. 전문용어는 괄호 풀이 |
| 향후 전망 관점 | "집을 사려는 사람 / 전세를 구하는 사람에게 무엇이 달라지는가"가 드러나게 쓴다 |
| 향후 전망 내용 | **현재 동향을 언급하지 않는다.** 앞으로 예상되는 바만. 조건부 서술("~할 경우 ~할 수 있다") |
| 분량 | 보고서 전체 공백 제외 **1,500자는 절대 최소선**, **목표 2,500~4,500자** |
| 이슈 섹션 분량 | 1개당 **250~400자** (2026-08-26 개정: 기존 700~1,200자에서 1/3로 축소) |
| 향후 전망 분량 | 매매+전월세 합쳐 **700~1,100자**, **본문(참고 기사 제외)의 30% 이상** |
| 사실 | 리서치 노트에 있는 내용만. 노트에 없는 수치·주장 금지 |

## 자동 실행

- **매주 수요일 오전 9시** 자동 실행.
- 이 저장소는 Linux 환경이므로 `scripts/run-weekly.sh` + crontab 엔트리 `0 9 * * 3` 로 등록한다.
  등록: `bash scripts/install-cron.sh`
- 컨테이너가 재생성되는 환경에서는 crontab이 유실되므로, Claude Code Routine(매주 수요일 09시)을
  병행 등록해 실행을 보장한다.
- 알림 수단: **터미널 로그 + 파일**. `scripts/notify.sh` 가 담당한다.
  - `logs/weekly-YYYY-MM-DD.log` — 상세 로그 (용량이 커서 .gitignore 대상)
  - `posts/YYYY-MM-DD/NOTIFY.txt` — **알림 본문 영구 사본, 커밋되어 남는다.**
    자동 실행은 컨테이너가 사라지므로 이 파일이 유일한 영구 기록이다.
- **실행 실패 시에도 실패 사유가 담긴 알림이 발송된다** (`notify.sh FAIL "사유"`).

## 글자수 카운트 방법

공백 제외 글자수는 반드시 실제로 세어 검증한다. 추정 금지.

```bash
# 통합 보고서 전체 검수 (글자수 + 향후 전망 비중 + 경어체 + 구조 + 금지 라벨)
bash scripts/count-chars.sh --report posts/YYYY-MM-DD/report-YYYY-MM-DD.md

# 조립 전 파트 파일 검사 (이슈 섹션 250~400자 / outlook 700~1100자)
bash scripts/count-chars.sh --part posts/YYYY-MM-DD/parts/*.md

# 글자수만 (임계값은 통합 보고서 기준)
bash scripts/count-chars.sh posts/YYYY-MM-DD/report-YYYY-MM-DD.md
```

`--report` 는 exit 0이면 통과, 1이면 미통과다. **통과할 때까지 고친다.**

향후 전망 비중은 **본문(참고 기사 섹션 제외) 대비**로 계산한다.
참고 기사는 URL 덩어리라 분모에 넣으면 비중이 왜곡되기 때문이다.

⚠ **파트 파일에는 기본 모드를 쓰지 마라.** 기본 모드의 임계값은 통합 보고서 1편 기준(최소 1,500자)이라
250~400자짜리 이슈 섹션에 적용하면 "FAIL(절대 최소선 미달)" 오탐이 난다. 파트는 `--part` 로 검사한다.

## 보고서 조립

파트가 모두 준비되면 손으로 이어 붙이지 말고 스크립트를 쓴다.

```bash
bash scripts/assemble-report.sh YYYY-MM-DD
# 표시 날짜/수집 시작일을 따로 지정할 때:
bash scripts/assemble-report.sh 2026-08-18 2026-08-20 2026-08-12
```

- 이슈 순서는 `research/topics.md` 의 주제 순서를 따른다.
- 참고 기사는 **리서치 노트의 "참고 기사" 목록에 있는 링크만** 주제당 3건씩 넣는다(링크 날조 방지).
- 파트에 잘못 들어간 코드펜스·`</content>` 류 태그를 자동 제거한다.

내부 구현은 마크다운 링크/헤딩 기호 등을 제외하지 않은 순수 본문 문자 기준이다.

⚠ **`wc -m` 을 직접 쓰지 마라.** 컨테이너·cron 환경은 `LANG` 이 비어 있는 경우가 많고,
그 상태의 `wc -m` 은 문자가 아니라 **바이트**를 센다. 한글은 UTF-8에서 3바이트라
글자수가 2~3배로 과대 계상된다(2026-08-12 실제 발생). `count-chars.sh` 는 python3 로
문자를 세고, python3가 없으면 `LC_ALL=C.UTF-8` 을 강제하는 폴백을 사용한다.
