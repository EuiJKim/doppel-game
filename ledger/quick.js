// 글에서 내역 읽기 — '점심 9000' 같은 한 줄, 카드 승인 문자 — 화면·저장소와 무관한 순수 함수
// (node ledger/test.js 로 검증). 읽은 글은 이 기기 안에서만 다루고 어디로도 보내지 않는다.

import { addMonths, daysInMonth, pad2 } from './logic.js';

const KO_DIGIT = { 영: 0, 공: 0, 일: 1, 이: 2, 삼: 3, 사: 4, 오: 5, 육: 6, 칠: 7, 팔: 8, 구: 9 };
const SMALL_UNIT = { 십: 10, 백: 100, 천: 1000 };
const BIG_UNIT = { 만: 10000, 억: 100000000 };
const MAX_AMOUNT = 100000000000; // 1000억 — 이보다 크면 금액이 아니라 번호로 본다

// 금액 한 덩어리를 원으로 읽는다: '9000' '9,000원' '4만5천' '1.5만' '오천오백원' '3만2천500'.
// 금액이 아니면 null. { value, won(원이 붙었나), unit(단위가 있나), korean(숫자 없이 한글만인가) }
export function readAmount(token) {
  let s = String(token || '').trim().replace(/^[₩￦+]/, '').replace(/[.,!?]+$/, '');
  const won = /원$/.test(s);
  if (won) s = s.slice(0, -1);
  s = s.replace(/,/g, '');
  if (!s || !/^[0-9.영공일이삼사오육칠팔구십백천만억]+$/.test(s)) return null;
  let total = 0; // 만·억까지 끝난 부분
  let section = 0; // 만 아래 (천·백·십)
  let num = null; // 아직 단위를 만나지 않은 숫자
  let digits = '';
  let unit = false;
  let lastBig = Infinity;
  let lastSmall = Infinity;
  const flush = () => {
    if (!digits) return true;
    if (num !== null || !/^\d+(\.\d+)?$/.test(digits)) return false;
    num = Number(digits);
    digits = '';
    return true;
  };
  for (const ch of s) {
    if (/[0-9.]/.test(ch)) {
      if (num !== null) return null; // '오5' 처럼 숫자가 겹친다
      digits += ch;
    } else if (ch in KO_DIGIT) {
      if (digits || num !== null) return null;
      num = KO_DIGIT[ch];
    } else if (ch in SMALL_UNIT) {
      if (!flush()) return null;
      const u = SMALL_UNIT[ch];
      if (u >= lastSmall) return null; // 단위는 큰 것부터 (천 → 백 → 십)
      section += (num ?? 1) * u;
      num = null;
      lastSmall = u;
      unit = true;
    } else {
      if (!flush()) return null;
      const u = BIG_UNIT[ch];
      if (u >= lastBig) return null;
      section += num ?? 0;
      total += (section || 1) * u;
      section = 0;
      num = null;
      lastBig = u;
      lastSmall = Infinity;
      unit = true;
    }
  }
  if (!flush()) return null;
  const korean = !/[0-9]/.test(s);
  const tail = num ?? 0;
  // 소수는 단위 앞에서만 ('1.5만'). '3.5' 는 금액이 아니다
  if (!Number.isInteger(tail)) return null;
  const value = Math.round(total + section + tail);
  if (!(value > 0) || value >= MAX_AMOUNT) return null;
  // 한글만으로 된 금액은 헷갈리기 쉽다 ('이', '천'): 두 글자 이상에 단위가 있거나 '원'이 붙어야 한다
  if (korean && !(unit && (won || s.length >= 2))) return null;
  return { value, won, unit, korean };
}

function dateOf(year, month, day, today) {
  if (!(month >= 1 && month <= 12)) return null;
  const pick = (y) => (day >= 1 && day <= daysInMonth(`${y}-${pad2(month)}`) ? `${y}-${pad2(month)}-${pad2(day)}` : null);
  const d = pick(year);
  if (!d) return null;
  // 올해로 보면 한 달 넘게 앞날이 되는 날짜는 작년 것이다 (1월에 적는 '12/30')
  const limit = `${addMonths(today.slice(0, 7), 1)}-${today.slice(8, 10)}`;
  return d > limit ? pick(year - 1) : d;
}

function shiftDay(today, n) {
  const [y, m, d] = today.split('-').map(Number);
  const t = new Date(y, m - 1, d + n);
  return `${t.getFullYear()}-${pad2(t.getMonth() + 1)}-${pad2(t.getDate())}`;
}

const DAY_WORD = { 오늘: 0, 어제: -1, 그제: -2, 그저께: -2, 엊그제: -2 };
const TYPE_WORD = { 지출: 'expense', 수입: 'income', 저축: 'saving' };

// 한 줄을 내역으로 읽는다: '점심 9000' '어제 택시 1만2천' '12/5 재료 4만5천' '수입 월급 300만'.
// { amount(없으면 0), memo, date(적지 않았으면 null), type(적지 않았으면 null) }
export function parseQuick(text, today) {
  const year = Number(today.slice(0, 4));
  let type = null;
  let date = null;
  // '12월 5일'은 한 덩어리로
  const src = String(text || '').replace(/(\d{1,2})월\s*(\d{1,2})일/g, '$1월$2일');
  const tokens = src.split(/\s+/).filter(Boolean);
  const rest = []; // { text, amt }
  for (const tok of tokens) {
    if (date === null && tok in DAY_WORD) {
      date = shiftDay(today, DAY_WORD[tok]);
      continue;
    }
    const md = tok.match(/^(\d{1,2})[/.](\d{1,2})\.?$/) || tok.match(/^(\d{1,2})월(\d{1,2})일$/);
    if (date === null && md) {
      const d = dateOf(year, Number(md[1]), Number(md[2]), today);
      if (d) {
        date = d;
        continue;
      }
    }
    if (type === null && tok in TYPE_WORD) {
      type = TYPE_WORD[tok];
      continue;
    }
    if (type === null && /^\+\S/.test(tok) && readAmount(tok)) type = 'income'; // '+300만'
    rest.push({ text: tok, amt: readAmount(tok) });
  }
  // '4만 5천'처럼 띄어 쓴 금액은 이어 붙인다 (앞 덩어리가 단위로 끝나고, 붙여도 금액일 때)
  for (let i = 0; i < rest.length - 1; i++) {
    const a = rest[i];
    const b = rest[i + 1];
    if (!a.amt || !b.amt || a.amt.won || !/[만억천백]$/.test(a.text.replace(/,/g, ''))) continue;
    const joined = readAmount(a.text + b.text);
    if (joined && joined.value === a.amt.value + b.amt.value) {
      rest.splice(i, 2, { text: a.text + b.text, amt: joined });
      i--;
    }
  }
  // 금액 후보가 여럿이면: 숫자로 쓴 것 > '원'이 붙은 것 > 단위가 있는 것 > 큰 것
  let best = -1;
  const score = (a) => (a.korean ? 0 : 4) + (a.won ? 2 : 0) + (a.unit ? 1 : 0);
  rest.forEach((r, i) => {
    if (!r.amt) return;
    const cur = best < 0 ? null : rest[best].amt;
    if (!cur || score(r.amt) > score(cur) || (score(r.amt) === score(cur) && r.amt.value > cur.value)) best = i;
  });
  const amount = best < 0 ? 0 : rest[best].amt.value;
  const memo = rest.filter((_, i) => i !== best).map((r) => r.text).join(' ').slice(0, 40);
  return { amount, memo, date, type };
}

// ── 카테고리 맞히기 ──

// 기본 카테고리를 떠올리게 하는 말 (예전에 적은 내역이 없을 때만 쓴다)
const HINTS = {
  c_food: ['점심', '저녁', '아침', '식사', '밥', '식당', '마트', '장보기', '배달', '치킨', '피자', '김밥', '국밥', '고기', '반찬', '술', '회식', '외식'],
  c_cafe: ['커피', '카페', '스타벅스', '투썸', '이디야', '메가커피', '빽다방', '컴포즈', '디저트', '간식', '빵', '베이커리', '편의점', 'gs25', '세븐일레븐', '이마트24', '아이스크림'],
  c_transit: ['택시', '버스', '지하철', '주유', '기름', '주차', '톨비', '하이패스', '기차', 'ktx', '교통', '대리'],
  c_living: ['다이소', '세제', '휴지', '생활용품', '철물'],
  c_home: ['월세', '관리비', '전기', '가스', '수도', '통신', '핸드폰', '휴대폰', '인터넷'],
  c_shop: ['쿠팡', '옷', '신발', '쇼핑', '백화점', '올리브영', '무신사'],
  c_beauty: ['재료'],
  c_health: ['병원', '약국', '약값', '치과', '헬스', '운동', '한의원'],
  c_fun: ['영화', '넷플릭스', '게임', '여행', '공연', '노래방', '유튜브', '숙소'],
  c_edu: ['책', '학원', '강의', '교육', '도서', '수업'],
  c_gift: ['선물', '축의', '조의', '경조', '부조'],
  i_pay: ['월급', '급여'],
  i_allow: ['용돈'],
  i_side: ['부수입', '알바'],
  s_bank: ['적금'],
  s_house: ['청약'],
  s_invest: ['투자', '주식', '펀드'],
  s_spare: ['비상금'],
};

const norm = (s) => String(s || '').toLowerCase().replace(/\s+/g, ' ').trim();
const words = (s) => norm(s).split(/[\s·,/]+/).filter((w) => w.length >= 2);

// 메모로 종류와 카테고리를 맞힌다. cats 는 고를 수 있는 카테고리(지운 것 제외), type 은 사람이 적은 종류(없으면 null).
// 순서: 예전에 같은 메모로 적은 것 → 비슷한 메모 → 카테고리 이름 → 흔한 말. 못 맞히면 { cat: null }
export function guessCat(txs, cats, memo, type = null) {
  const key = norm(memo);
  const ok = new Map(cats.filter((c) => !type || c.type === type).map((c) => [c.id, c]));
  if (!key || !ok.size) return { cat: null, type, how: null };
  const hit = (id, how) => ({ cat: id, type: ok.get(id).type, how });
  const past = txs.filter((t) => !t.deleted && t.memo && ok.has(t.cat)).sort((a, b) => (b.createdAt || 0) - (a.createdAt || 0)).slice(0, 500);
  // 1. 같은 메모로 적은 가장 최근 내역
  const same = past.find((t) => norm(t.memo) === key);
  if (same) return hit(same.cat, 'history');
  // 2. 비슷한 메모: 한쪽이 다른 쪽을 품거나 같은 낱말이 있는 내역들 가운데 가장 자주 고른 카테고리
  const mine = new Set(words(key));
  const votes = new Map();
  past.forEach((t, i) => {
    const m = norm(t.memo);
    const near = (key.length >= 2 && m.includes(key)) || (m.length >= 2 && key.includes(m)) || words(m).some((w) => mine.has(w));
    if (near) votes.set(t.cat, (votes.get(t.cat) || 0) + 1 + 1 / (i + 2)); // 최근 것에 조금 더
  });
  if (votes.size) return hit([...votes].sort((a, b) => b[1] - a[1])[0][0], 'history');
  // 3. 카테고리 이름 ('카페·간식'은 카페, 간식 어느 쪽이든)
  for (const c of ok.values()) {
    if (words(c.name).some((w) => key.includes(w)) || key === norm(c.name)) return hit(c.id, 'name');
  }
  // 4. 흔한 말
  for (const [id, list] of Object.entries(HINTS)) {
    if (ok.has(id) && list.some((w) => key.includes(w))) return hit(id, 'hint');
  }
  return { cat: null, type, how: null };
}

// ── 카드·은행 문자 ──

// 카드 승인 문자나 은행 알림에서 금액·가게·날짜를 읽는다. 그런 문자로 보이지 않으면 null.
// { amount, memo, date, type, canceled }
export function parsePayment(text, today) {
  const raw = String(text || '');
  if (!/승인|결제|출금|입금|이용|체크카드|사용/.test(raw) || !/\d/.test(raw)) return null;
  const canceled = /취소/.test(raw);
  const type = /입금/.test(raw) && !/출금|승인|결제/.test(raw) ? 'income' : 'expense';
  // 덩어리가 붙어 오는 문자가 많다 — 금액·괄호·날짜 둘레를 띄운다
  const spaced = raw
    .replace(/[\r\n]+/g, ' ')
    .replace(/\[[^\]]*\]/g, ' ')
    .replace(/\([^)]*\)/g, ' ')
    .replace(/(누적|잔액|잔여|한도|합계)\s*:?\s*[\d,]+\s*원?/g, ' ')
    .replace(/(\d[\d,]*)\s*원/g, ' $1원 ')
    .replace(/(?<!\d)(\d{1,2}\/\d{1,2})(?!\d)/g, ' $1 ')
    .replace(/(\d{1,2}:\d{2}(?::\d{2})?)/g, ' $1 ');
  const tokens = spaced.split(/\s+/).filter(Boolean);
  let amount = 0;
  let date = null;
  const keep = [];
  for (let i = 0; i < tokens.length; i++) {
    const tok = tokens[i];
    const won = tok.match(/^(\d[\d,]*)원$/);
    if (won) {
      if (!amount) amount = Number(won[1].replace(/,/g, ''));
      continue;
    }
    const md = tok.match(/^(\d{1,2})\/(\d{1,2})$/);
    if (md) {
      date ||= dateOf(Number(today.slice(0, 4)), Number(md[1]), Number(md[2]), today);
      continue;
    }
    // '출금 50,000'처럼 원이 없는 은행 알림
    if (!amount && /^(출금|입금|승인|결제)$/.test(tok) && /^\d[\d,]*$/.test(tokens[i + 1] || '')) {
      amount = Number(tokens[i + 1].replace(/,/g, ''));
      i++;
      continue;
    }
    if (/^\d{1,2}:\d{2}/.test(tok)) continue; // 시각
    if (/Web발신|승인|일시불|할부|취소|결제|사용|이용|출금|입금|체크|누적|잔액|잔여|한도|해외|국내/.test(tok)) continue;
    if (/카드$|은행$|뱅크$|페이$/.test(tok)) continue;
    if (/\*/.test(tok) || /님$/.test(tok)) continue; // 가린 이름·카드 번호
    if (/^[\d,.-]+$/.test(tok)) continue; // 카드 끝자리·계좌
    if (/^[A-Za-z]$/.test(tok)) continue; // '현대카드 M'의 M
    keep.push(tok);
  }
  if (!amount) return null;
  return { amount, memo: keep.join(' ').slice(0, 40), date, type, canceled };
}

// 밖에서 들어온 글(주소·공유)을 내역으로 읽는다: 카드 문자면 그렇게, 아니면 한 줄 입력으로
export function readEntry(text, today) {
  const pay = parsePayment(text, today);
  if (pay) return pay;
  return { ...parseQuick(String(text || '').replace(/[₩￦]|KRW/gi, ' '), today), canceled: false };
}
