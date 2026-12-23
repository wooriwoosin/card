# 민정 팀케어카드 한도체크

본부 통합 팀케어 한도와 부서(팀장)별 배정 한도를 월별로 관리하는 웹앱입니다.
카드사 승인내역 엑셀을 올리면 등록된 카드 내역만 Supabase에 저장되고, 지난달 내역도 계속 볼 수 있습니다.

- **현황**: 본부 통합 잔여한도, 부서별 배정 한도 · 사용액 · 잔여
- **승인내역 · 차감**: 부서 → 카드별 승인내역, 다른 한도로 쓴 건 "제외", 일부 금액 수기 차감
- **설정**: 본부 이름, 월별 한도(본부 · 부서), 부서 · 팀장, 카드 끝 4자리 → 사용자 · 부서

## 처음 설정 (한 번만)

### 1. Supabase 프로젝트
1. https://supabase.com 에서 새 프로젝트를 만듭니다. 리전은 Seoul을 추천합니다.
2. 왼쪽 **SQL Editor**에서 `supabase/schema.sql` 내용을 붙여넣고 **Run**을 누릅니다.
   표가 만들어지고, 유통사업부와 카드 5장(8341 · 5152 · 1645 · 6116 · 0273)이 기본으로 들어갑니다.
3. **Authentication → Sign In / Providers**에서 **Allow new users to sign up**을 끕니다.
   켜두면 주소를 아는 누구나 가입해서 데이터를 볼 수 있습니다.
4. **Authentication → Users → Add user**로 쓸 사람 계정(이메일 · 비밀번호)을 만듭니다.
   "Auto Confirm User"에 체크하세요.

### 2. 연결 정보 넣기
**Project Settings → API**의 Project URL과 `anon` `public` 키를 `config.js`에 넣습니다.

```js
window.TEAMCARE_CONFIG = {
  supabaseUrl: 'https://xxxx.supabase.co',
  supabaseAnonKey: 'eyJ...'
};
```

`anon` 키는 공개돼도 되는 키입니다. 로그인한 사람만 데이터를 읽고 쓸 수 있게 막혀 있습니다.
`service_role` 키는 절대 넣지 마세요.

### 3. 배포 (Vercel)
1. https://vercel.com 에 GitHub 계정으로 로그인 → **Add New → Project** → 이 저장소 선택
2. Framework Preset은 **Other**로 두고, 빌드 설정 없이 **Deploy**
3. 받은 주소(`https://….vercel.app`)를 팀에 공유하면 됩니다. 이후 이 저장소에 푸시하면 자동으로 다시 배포됩니다.

정적 파일(`index.html`, `config.js`)뿐이라 Netlify, Cloudflare Pages 등 다른 곳에 올려도 됩니다.

## 매달 쓰는 법
1. 로그인 → 상단 `‹ 2026-12 ›`에서 볼 달을 고릅니다.
2. 처음 쓰는 달이면 **설정**에서 본부 통합 한도와 부서별 배정 한도를 확인합니다.
   한도는 바꾸기 전까지 다음 달에도 같은 금액이 이어집니다.
3. **카드사 엑셀 올리기**로 승인내역 엑셀을 여러 개 한꺼번에 올립니다. 끌어다 놓아도 됩니다.
   - 이미 올린 건은 중복 없이 갱신되고, "제외" 표시도 그대로 남습니다. 월 중간에 다시 올려도 됩니다.
   - 취소건(`29,000 (-29,000)`)은 자동으로 빠집니다.
   - 설정에 등록되지 않은 카드 내역은 저장하지 않습니다.
4. 다른 한도로 쓴 건은 **승인내역 · 차감**에서 "제외"를 누르고, 일부 금액만 뺄 때는 수기 차감을 씁니다.

## 파일
- `index.html` — 앱 전체
- `config.js` — Supabase 연결 정보
- `supabase/schema.sql` — 표 · 권한 · 기본 데이터 (여러 번 실행해도 안전)
