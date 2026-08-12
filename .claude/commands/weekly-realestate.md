---
description: 이번 주 부동산 최대 이슈 3개를 수집·리서치·집필·검수해 블로그 글 3편을 완성한다
allowed-tools: Bash, Read, Write, Edit, Glob, Grep, WebFetch, WebSearch, Task
---

# /weekly-realestate — 주간 부동산 이슈 블로그 파이프라인

## ⛔ 절대 규칙 (예외 없음 — 모든 단계에 적용)

1. **날짜 확인 우선**: 어떤 작업이든 시작하기 전 반드시 `date "+%Y-%m-%d %A"` 를 Bash로 실행해 오늘 날짜와 요일을 확인한다. 확인한 날짜를 기준으로 "이번 주"(월요일~오늘)를 계산한다. 기억이나 추측으로 날짜를 판단하는 것을 금지한다.
2. **미루기 절대 금지**: "다음에 하겠다", "이후 단계에서 진행하겠다", "원하시면 작성해드리겠다" 같은 유예 발언을 금지한다. 계획을 세웠으면 같은 세션 안에서 끝까지 실행해 **3개의 글을 모두 완성한다.** 중간에 사용자 승인을 기다리며 멈추지 않는다.
3. **근거 없는 서술 금지**: 실제로 읽은 기사에 근거해서만 작성한다. 기사 원문을 못 읽었으면 다른 기사로 대체하고, 절대 지어내지 않는다.
4. **저작권 준수**: 기사 원문을 그대로 복사하지 않는다. 모두 자기 표현으로 재작성하고, 인용이 꼭 필요하면 짧게 하고 출처를 남긴다.

---

## 실행 절차

이 커맨드는 **끝까지 자동으로 진행한다.** 각 단계 사이에 사용자에게 확인을 구하지 않는다.

### 단계 0 — 날짜 확인 및 디렉터리 생성

```bash
date "+%Y-%m-%d %A"
```

출력된 날짜를 `TODAY` 로 삼는다. **이 값만 사용한다. 추측 금지.**
이번 주 범위 = 이번 주 월요일 ~ TODAY. 기사 수집 범위 = TODAY 기준 최근 7일.

```bash
TODAY=$(date "+%Y-%m-%d")
mkdir -p "posts/$TODAY/research" logs
```

### 단계 1 — issue-scout 호출 (주제 3개 확정)

`issue-scout` 서브에이전트를 **1개** 호출한다. 프롬프트에 반드시 포함할 것:

- 오늘 날짜 (`TODAY`)와 요일
- 1차 소스: `https://fin.land.naver.com/news?type=list` (필수)
- JS 렌더링 실패 시 내부 API·페이지네이션·백업 소스로 즉시 전환할 것
- 최소 40건 이상 수집, 최근 7일 필터
- 주제 3개는 서로 겹치지 않을 것, 주제당 관련 기사 최소 5건
- 출력 경로: `posts/$TODAY/research/topics.md`

완료 후 `posts/$TODAY/research/topics.md` 를 Read로 읽어 **주제 3개의 이름·슬러그·기사 링크**를 확보한다.
파일이 없거나 주제가 3개 미만이면 issue-scout를 다시 호출한다. 그냥 진행하지 않는다.

### 단계 1.5 — 기사 원문 접근성 확인 및 캐시 (환경 의존)

news-researcher는 Bash가 없다. 따라서 **호출자가 먼저 WebFetch로 기사 원문을 읽을 수 있는지 확인한다.**

```bash
# topics.md 의 기사 링크 하나를 WebFetch로 시험 호출
```

- WebFetch가 정상 동작하면 → 단계 2로 바로 간다(각 researcher가 직접 WebFetch).
- WebFetch가 `unable to fetch` 로 거부하면 → **기사 원문을 curl로 미리 캐시한다:**

```bash
bash scripts/fetch-articles.sh "posts/$TODAY/research/topics.md" "posts/$TODAY/research/raw"
```

성공/실패 건수를 확인하고, 각 주제당 최소 5건이 확보됐는지 검증한다. 그 뒤 단계 2에서 각
researcher에게 **자기 주제의 캐시 디렉터리 경로를 알려주고 WebFetch 대신 Read를 쓰게 한다.**
캐시된 본문은 실제 기사 원문이므로 절대 규칙 3을 그대로 만족한다.

### 단계 2 — news-researcher 3개 병렬 호출

`news-researcher` 서브에이전트 **3개를 한 번의 응답에서 동시에** 호출한다(병렬).
각 인스턴스에 전달할 것:

- 담당 주제명 1개와 슬러그
- 그 주제의 관련 기사 링크 목록 (topics.md에서 추출한 전체)
- 오늘 날짜 `TODAY`
- 출력 경로: `posts/$TODAY/research/{슬러그}.md`
- 정리 항목: 수치(가격·거래량·금리·공급량) / 정책 내용 / 발표 주체 / 발표 시점 / 상충되는 시각

3개 노트 파일이 모두 생성됐는지 Glob으로 확인한다.

### 단계 3 — blog-writer 3개 호출

`blog-writer` 서브에이전트를 주제당 1개씩 **3개** 호출한다.
각 인스턴스에 전달할 것:

- 리서치 노트 경로: `posts/$TODAY/research/{슬러그}.md`
- 출력 경로: `posts/$TODAY/post-{N}-{슬러그}.md` (N = 1,2,3)
- 오늘 날짜 `TODAY`
- 기준 재확인: **"~이다" 체 통일 / 공백 제외 500자 이상은 최소선, 목표 1,500~2,500자 / 시장 영향 분석 섹션 30% 이상 / 6개 섹션 구성**

### 단계 4 — editor-reviewer 검수 (통과할 때까지 반복)

`editor-reviewer` 서브에이전트를 호출해 3편을 검수한다. 전달할 것:

- 글 3편 경로 + 대응 리서치 노트 3개 경로
- 검수 항목 5가지: ①글자수 Bash 실측 ②경어체 위반 ③시장 영향 분석 섹션 ④노트 대조 ⑤원문 복붙

검수 후 호출자(이 커맨드)가 **직접 재검증한다.** 에이전트 보고를 그대로 믿지 않는다:

```bash
bash scripts/count-chars.sh posts/$TODAY/post-*.md
bash scripts/count-chars.sh --section "시장 영향 분석" "전망 및 정리" posts/$TODAY/post-*.md
grep -nE '(습니다|합니다|입니다|해요|예요|이에요|네요|드립니다)' posts/$TODAY/post-*.md
```

- 500자 미만이거나, 경어체가 1건이라도 남아 있거나, 시장 영향 분석이 30% 미만이면
  **통과시키지 말고** editor-reviewer를 재호출하거나 blog-writer를 재호출한다.
- **3편 전부가 기준을 통과할 때까지 이 루프를 반복한다.** 최대 3회 반복 후에도 미달이면
  미달 항목을 SUMMARY.md와 알림에 정직하게 명시한다(숨기지 않는다).

### 단계 5 — SUMMARY.md 작성

`posts/$TODAY/SUMMARY.md` 를 작성한다. 글자수는 반드시 실측값을 넣는다.

```markdown
# 주간 부동산 이슈 리포트 — YYYY-MM-DD (요일)

- 실행일: YYYY-MM-DD (요일)
- 수집 기간: YYYY-MM-DD ~ YYYY-MM-DD
- 수집 기사 수: N건
- 1차 소스: https://fin.land.naver.com/news?type=list

## 이번 주 주제 3선

| # | 주제 | 글자수(공백 제외) | 시장 영향 분석 비중 | 파일 |
|---|---|---|---|---|
| 1 | {주제1} | N자 | NN% | posts/YYYY-MM-DD/post-1-{슬러그}.md |
| 2 | {주제2} | N자 | NN% | posts/YYYY-MM-DD/post-2-{슬러그}.md |
| 3 | {주제3} | N자 | NN% | posts/YYYY-MM-DD/post-3-{슬러그}.md |

## 주제별 한 줄 요약
1. {주제1} — …
2. {주제2} — …
3. {주제3} — …

## 검수 결과
- 문체("~이다" 체) 위반: N건 → 수정 완료
- 최소 분량(500자) 충족: 3/3
- 시장 영향 분석 섹션 30% 이상: 3/3
- 리서치 노트 대조 이상: N건 → 수정 완료

## 산출 파일
- posts/YYYY-MM-DD/research/topics.md
- posts/YYYY-MM-DD/research/{슬러그1,2,3}.md
- posts/YYYY-MM-DD/post-{1,2,3}-{슬러그}.md
- posts/YYYY-MM-DD/SUMMARY.md
```

### 단계 6 — 알림 발송

```bash
bash scripts/notify.sh OK "$TODAY"
```

`notify.sh` 는 `posts/$TODAY/SUMMARY.md` 를 읽어 날짜·주제 3개·각 글 글자수·파일 경로를
알림 본문에 담아 발송하고 `logs/weekly-$TODAY.log` 에 기록한다.

**어느 단계에서든 실패해 파이프라인을 중단해야 하면 반드시 실패 알림을 보낸다:**

```bash
bash scripts/notify.sh FAIL "$TODAY" "실패 사유를 구체적으로"
```

---

## 완료 보고

마지막에 사용자에게 다음을 보고한다.

- 오늘 날짜와 요일 (`date` 출력 기준)
- 글 3편의 **제목 / 공백 제외 글자수(실측) / 저장 경로**
- 검수 통과 여부
- 알림 발송 결과
