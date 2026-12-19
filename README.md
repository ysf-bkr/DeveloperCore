# DeveloperCore

**Sürüm / Version: 0.1.0**

**OpenCode için çok ajanlı, kanıt odaklı yazılım geliştirme orkestratörü.**

**Kimin için?** Tek geliştiriciler ve küçük ekipler (1–5 kişi) için tasarlandı; özellikle her adımın komut çıktısıyla kanıtlandığı, "çalışıyor" iddiasının bedelinin ödendiği işler: uyum/regülasyon gerektiren projeler, SLA taahhütlü servisler, teknik borç temizliği. Kurumsal ölçek (100+ görev, paralel takım, çok kullanıcılı akış) bilinçli olarak kapsam dışıdır.

**Who is this for?** Solo developers and small teams (1–5 people), especially work where every step must be proven by command output: compliance/regulatory projects, SLA-bound services, technical-debt cleanup. Enterprise scale (100+ tasks, parallel teams, multi-user flow) is deliberately out of scope.

---

# TÜRKÇE

## Bu proje ne?

DeveloperCore, OpenCode içinde çalışan bir **ajan orkestrasyon paketidir**. Tek bir sorumluluk üstlenir: bir yazılım projesini, dokümanlarda yazan kabul kriterlerine göre, **her adımı komut çıktısıyla kanıtlanarak** bitirmek.

Bunu üç role böler:

- **DeveloperCore** (orkestratör) — planlar, görevleri yazar, işi dağıtır, sonucu denetler
- **Uzmanlar** (Backend, Frontend, Database, Mobile, Security) — kodu yazar
- **Tester** — gerçek testler yazar ve çalıştırır; üretim kodunu **düzenleyemez**

Bir görev ancak Tester'ın komut çıktısı üretmesiyle "geçti" sayılır. İddia kabul edilmez; bu kural ajan talimatında değil, takip betiğinin kodunda **fiziksel olarak zorunludur**.

## Ne yapar, ne yapmaz?

**Yapar:**
- Projeyi `AGENTS.md` + `docs/` kurallarına göre yönetir; görevleri `tasks/TODO.md`'ye yazar
- Her görevi ilgili uzmana, tam bir bağlam paketiyle devreder (alt ajanlar boş bağlamla başlar)
- Tester'dan gerçek test çıktısı ister; PASS kanıtsız, FAIL nedensiz reddedilir
- Her atamayı, geçiş geçmişini ve kanıtı SQLite'a kaydeder (`.opencode/tasks.db`)
- Kaldığı yerden devam eder: kayıtlar güvenilirse oradan, güvenilmiyorsa **kod ile dokümanları madde madde kıyaslayarak** (gap analysis) durumu yeniden çıkarır
- Kurulum sırasında TokenEconomizer eklentisini bağlar (token maliyeti optimizasyonu, `--no-tokeneconomizer` ile kapatılabilir)

**Yapmaz:**
- Test onayı olmadan hiçbir görevi "bitti" saymaz
- Alt ajanlar birbirini çağıramaz (zincir tek yönlüdür: sadece DeveloperCore başlatır)
- **Orkestratör asla kod yazmaz/düzenlemez** — her uygulama ilgili uzmana devredilir ve orkestratör raporu bekler; orkestratörün shell erişimi de buna göre daraltılmıştır (tracker, salt-okunur git, kurulum aracıları)
- `.opencode/**` (ajan tanımları, `track.mts`, şablonlar, komutlar) **tüm ajanlar için salt okunurdur** — hiçbir ajan kendi denetim mekanizmasını düzenleyemez; uzmanların ve Tester'ın `track.mts` erişimi de kısıtlıdır (uzmanlar: hiç yok; Tester: yalnız `finish/show/list/summary`)
- `tasks/` dizinini kurulumda kopyalamaz; projede ihtiyaç olunca kendisi oluşturur
- Kanıtı olmayan "görünüşte tamam" durumunu asla `COMPLIANT` yazmaz (`NOT_REVIEWED` yazar)

## Ajanlar

| Ajan | Mod | Sorumluluk | Zorunlu skill |
| --- | --- | --- | --- |
| **DeveloperCore** | primary | Planlama, dağıtım, denetim, kayıt | — |
| **Backend** | subagent | Servis/API, Node/Express/TS/Prisma | `backend-dev-guidelines` |
| **Frontend** | subagent | Arayüz, tasarım sistemi, tema, erişilebilirlik, i18n | `frontend-design`, `theme-factory` |
| **Database** | subagent | Şema, migration, indeks/sorgu, transaction | `backend-dev-guidelines` |
| **Mobile** | subagent | React Native/Expo, performans, FlashList, Hermes | `react-native-best-practices` |
| **Security** | subagent | OWASP, auth, validasyon, secret/dependency güvenliği | `security-and-hardening` |
| **Tester** | subagent | Gerçek testler, kanıtlı PASS/FAIL | `webapp-testing` |

**Desteklenen stack'ler (skill bazlı disiplin):** Node.js/Express/TypeScript/Prisma (`backend-dev-guidelines`), **Go** (`go-backend`), **Rust** (`rust-backend`), **React** (`react-frontend`), **Vue 3** (`vue-frontend`), **Next.js** (`nextjs-fullstack`), **TypeScript strict** (`typescript`), **React Native CLI/Expo** (`react-native-best-practices`). Proje `AGENTS.md`'si stack'i beyan eder; ilgili stack skill'inin kuralları ve doğrulama komutları **bağlayıcıdır**. Mevcut projelerde ise tersine: projenin kendi mevcut konvensiyonları skill varsayılanlarını yener — skill'ler kalite tabanıdır, kalıp değil. Orkestratör açılışta stack'i proje dosyalarından (`go.mod`, `Cargo.toml`, `package.json`, `next.config.*`…) tespit eder.

**Varsayılan modeller OpenCode ile birlikte gelen ücretsiz `opencode/*` modelleridir** — API anahtarı gerektirmezler, her kurulumda kutudan çıkar: doğrulama zinciri (DeveloperCore + Tester) `opencode/nemotron-3.5-super-vl-free`, uzmanlar `opencode/deepseek-v4.1-flash-free` kullanır. Kurulum yine de `opencode models` listesinden gerçek listeyle çözümler; paketteki varsayılan o makinede yoksa otomatik olarak erişilebilir bir model seçer ve uyarır.

### İki modelli yapı

Ajanlar iki gruba ayrılır ve kurulumda her grup için ayrı model seçilir:

| Grup | Ajanlar | Rol | Varsayılan | Öneri |
|---|---|---|---|---|
| **Doğrulama zinciri** | DeveloperCore (orkestratör) + Tester | Planlar, denetler, PASS verir — kanıt zincirinin güvenliği bu iki role bağlı | `opencode/nemotron-3.5-super-vl-free` | **En güçlü erişilebilir modeli seçin** |
| **Uzmanlar** | Backend, Frontend, Database, Mobile, Security | Kodu yazar; çıktıları zaten Tester tarafından kanıtlanır | `opencode/deepseek-v4.1-flash-free` | Dengeli/ekonomik model yeterli |

Aynı grubun ajanları aynı modeli paylaşır; iki farklı model kullanmak zorunda değilsiniz (tek model de geçerli). Varsayılanlar yalnızca bir başlangıç noktasıdır — kurulum her makinede gerçek model listenize göre yeniden çözümlenir.

## Kurulum

### Tek prompt (önerilen — her makinede çalışır)

Hedef proje dizininde OpenCode'u açın ve şunu yapıştırın:

> DeveloperCore kurulumunu yap. Kaynak: GitHub — https://github.com/ysf-bkr/DeveloperCore.git. Adımlar: (1) proje kökünde olduğunu doğrula, (2) kurulum betiğini indir ve çalıştır: `curl -sL https://raw.githubusercontent.com/ysf-bkr/DeveloperCore/main/install.py -o /tmp/dc-install.py && python3 /tmp/dc-install.py --repo-url https://github.com/ysf-bkr/DeveloperCore.git` (Python yoksa: `curl -sL https://raw.githubusercontent.com/ysf-bkr/DeveloperCore/main/install.sh -o /tmp/dc-install.sh && bash /tmp/dc-install.sh --repo-url https://github.com/ysf-bkr/DeveloperCore.git`), (3) çıktıdan 7 ajan, 15 skill, instructions, templates, 7 slash komutu, track.mts ve TokenEconomizer eklentisinin kurulduğunu doğrula, (4) `opencode.json`'da `instructions`/`commands` eklendiğini ve mevcut ayarların korunduğunu kontrol et, (5) `opencode models` ile model listesini gösterip ajan grupları (orkestratör+Tester, uzmanlar) için model seçimi sor, (6) `opencode service restart` çalıştır ve özet ver.

Yerel bir kopyanız varsa 2. adımda onu da kullanabilirsiniz: `bash <yerel-dizin>/install.sh`.

### Elle kurulum

| Platform | Komut |
|---|---|
| macOS / Linux | `curl -sL https://raw.githubusercontent.com/ysf-bkr/DeveloperCore/main/install.sh -o /tmp/dc-install.sh && bash /tmp/dc-install.sh` |
| Windows (CMD) | `git clone https://github.com/ysf-bkr/DeveloperCore.git && cd DeveloperCore && install.bat` |
| Windows (PowerShell) | `git clone https://github.com/ysf-bkr/DeveloperCore.git && cd DeveloperCore && powershell -ExecutionPolicy Bypass -File install.ps1` |
| GitHub URL | `python3 install.py --repo-url https://github.com/ysf-bkr/DeveloperCore.git` |

### Python gerekmez (kurulum da, görev takibi de)

Takip betiği `track.mts` saf Node.js'dir (`node:sqlite` + `child_process`, bağımlılık yok) — OpenCode kurulu her makinede çalışır. Kurulum tarafında Python yalnızca `install.py`'nin tam özellikli yolunu zenginleştirir:

| Platform | Python varsa | Python yoksa |
|---|---|---|
| macOS / Linux | `install.py` (tam özellik: dinamik model, GitHub klonu) | `install.sh` → saf bash + Node.js ile JSON birleştirme |
| Windows (CMD) | `install.py` | `install.bat` → PowerShell'e düşer |
| Windows (PowerShell) | `install.py` | `install.ps1` → native `ConvertFrom-Json` |

Node.js OpenCode ile zaten gelir; Python hiç olmasa da kurulum **ve** kanıtlı görev takibi çalışır. Python varsa kurulumda dinamik model çözümleme de devreye girer.

### TokenEconomizer

Kurulum, Microsoft'un [TokenEconomizer](https://github.com/microsoft/TokenEconomizer) eklentisini de bağlar (MIT; SWE-Bench'te %18–31 maliyet düşüşü). Clone `~/TokenEconomizer` konumunda kalır, eklenti `~/.config/opencode/plugins/tokeneconomizer.ts` olarak bağlanır. `--no-tokeneconomizer` ile devre dışı bırakılır. **Not:** OpenCode desteği yukarı akışta *experimental* olarak işaretlidir.

## Görev takibi (kanıtlı)

Her alt-ajan ataması `.opencode/tasks.db`'ye yazılır: ajan, görev, durum, **kanıt**, kabul kriteri, deneme numarası ve append-only geçiş geçmişi.

**Zorlayıcı kurallar (tracker kodında):**
- `PASS` yalnızca **Tester kaydında** verilebilir; doğrulama komutu **atanınca `--command` ile kaydedilir** ve tracker o komutu **kendisi çalıştırır** — exit code 0 değilse PASS reddedilir; `true` gibi sonradan uydurulmuş komut kayıtlıyla eşleşmezse reddedilir
- Uzman kayıtları `implemented` ile biter; Tester geçince **yalnızca `implemented` durumundaki** uzman kayıtları otomatik `PASS` alır ("via Tester #id" — uzmanın kendi uygulama notu korunur); hiç başlanmamış (`assigned`/`running`) kayıt asla PASS olmaz, orkestratöre açıkça bildirilir
- `FAIL` somut neden ister; **FAIL edilmiş kayda `retry` açmadan yeniden FAIL yazılamaz** (eski başarısızlık nedeni asla ezilmez); her deneme ayrı kayıt; **(görev kimliği, ajan) başına en fazla 3 deneme** — sonra insana döner
- Görev kimliği (`task_ref`) TODO maddesinin **stabil kimliğidir** (`TASK-N`) ve her atamada birebir aynı kullanılır — yeniden yazılırsa (paraphrase) deneme sayacı sıfırlanır
- **Paralel güvenlik:** `assign` atomik bir claim'dir — aynı `(task_ref, agent)` için ikinci canlı atama reddedilir; uzun işlerde `heartbeat` ile lease yenilenir; `--depends-on` ön koşul görevi PASS olmadan açtırmaz; `--files` ile kaydedilen hedef dosyalar çakışırsa ikinci görev reddedilir; her geçişte **actor** (kullanıcı/oturum) kaydedilir. SQLite WAL modunda çalışır, böylece eşzamanlı oturumlar birbirini engellemez

İleri seviye (elle): `node .opencode/scripts/track.mts {init|assign|start|finish|retry|heartbeat|next|show|list|summary}` — DB yolu `DEVELOPERCORE_TRACK_DB`, komut zaman aşımı `DEVELOPERCORE_CMD_TIMEOUT`, deneme limiti `DEVELOPERCORE_MAX_ATTEMPTS`, lease süresi `DEVELOPERCORE_LEASE_SECONDS` (varsayılan 3600 sn), aktör `DEVELOPERCORE_ACTOR` / `--owner` ile değiştirilir. `next`, ön koşulları tamamlanmış hazır atamaları listeler. **Paralel turlar** (2–3 görev) yalnızca dosyalar ve doğrulama komutları birbirinden izole ise açılır; aksi halde görevler sırayla yürütülür.

| Komut | İşlev |
|---|---|
| `/tasks` | Tüm görevler + ajan bazlı özet (kanıtsız PASS uyarısıyla) |
| `/task-add Backend "görev"` | Yeni görev ata |
| `/task-filter Backend PASS` | Ajan/duruma göre süz |
| `/task-show 3` | Kanıt + kriter + geçmiş dahil tam kayıt |
| `/task-finish 5 PASS` | Tracker, atamada kayıtlı komutu kendisi çalıştırır; exit 0 → PASS |
| `/task-finish 3 FAIL "neden"` | Somut nedenle başarısız kaydı |
| `/task-retry 3` | FAIL göreve yeni deneme aç (eski kayıt korunur) |
| `/security-scan` | Kodda temel tehlikeli pattern taraması (isteğe bağlı) |

İleri seviye (elle): `node .opencode/scripts/track.mts {init|assign|start|finish|retry|heartbeat|next|show|list|summary|report}` — DB yolu `DEVELOPERCORE_TRACK_DB`, komut zaman aşımı `DEVELOPERCORE_CMD_TIMEOUT`, deneme limiti `DEVELOPERCORE_MAX_ATTEMPTS`, lease süresi `DEVELOPERCORE_LEASE_SECONDS` (varsayılan 3600 sn), aktör `DEVELOPERCORE_ACTOR` / `--owner` ile değiştirilir. `next` hazır atamaları listeler, `report` kanıt kapsamını özetler.

## Güvenlik taraması (isteğe bağlı)

`security-monitor` skill'i ve `/security-scan` komutu, kodda temel tehlikeli pattern'leri arar (sıfır bağımlılık, sadece Node):

- **Tarananlar:** string-build SQL sorguları (SQLi), `eval`/`new Function`, hardcoded secret görünümlü string'ler, `exec*` içinde interpolasyon, `innerHTML`/`dangerouslySetInnerHTML` (XSS), zayıf hash (md5/sha1), güvensiz serileştirme (`pickle`/`unserialize`/`yaml.load`), güvenlik değeri için `Math.random()`
- **Kullanım:** `/security-scan` veya `node .opencode/scripts/security-check.mts src apps`
- **Tracker kapısı olabilir:** `assign ... --command "node .opencode/scripts/security-check.mts src"` → exit 0 şartı PASS için zorunlu
- **Dürüst sınır:** pattern bazlı kaba bir filtredir; taint analizi, dependency audit (`npm audit` ayrı çalıştırın) ve secret-history taraması YOKTUR. Temiz sonuç "güvenli" demek değildir.

## Kaldığı yerden devam

- **Kayıtlar güvenilirse:** `STATUS.md` + TODO'daki ilk işaretsiz maddeden devam; kayıttan sonraki commit'ler varsa etkilenen öğeler yeniden doğrulanır
- **tasks/ boş ama kod varsa:** docs'taki her kabul kriteri kodla madde madde karşılaştırılır ve `COMPLIANT / PARTIALLY_COMPLIANT / NOT_IMPLEMENTED / NON_COMPLIANT / NOT_REVIEWED / BLOCKED / AMBIGUOUS / VERIFIED_AFTER_FIX` ile sınıflandırılır; eksikler TODO'ya görev olur
- **Yeni proje:** sorular sorulur, numaralı docs + `AGENTS.md` (tek kural dosyası, `apps/` monorepo yapısı) üretilir

## Dosya yapısı

```text
DeveloperCore/
├── install.py / .sh / .bat / .ps1   # kurulum (Python'suz fallback'li)
├── agents/          # 7 ajan tanımı
├── skills/          # 15 skill (Node/TS/Go/Rust, React/Vue/Next/RN, security, test...)
├── commands/        # 7 slash komutu (/tasks, /task-*, /security-scan)
├── scripts/         # track.mts + plan-check.mts + router.mts + scheduler.mts + security-check.mts + check-consistency.mts + verify.sh
├── instructions/    # skill-auto.md (otomatik skill eşleştirme)
└── templates/       # AGENTS.md house rules + tasks/ dosya şablonları
```

(`tasks/` dizini repo'da değil: kurulumda hedef projeye kopyalanmaz, orkestratör ihtiyaç duyunca şablonlardan üretir.)

## Kanıtlanmış uçtan uca akış

16 Aralık 2026'da gerçek bir mini proje ile baştan sona test edildi: **Users API** (Express 5 + `node:sqlite`, gerçek SQLite dosyası, mock yasak — AGENTS.md kuralı).

| Adım | Kanıt |
|---|---|
| Kurulum | `install.py` → 7 ajan + tracker + şablonlar hedef projeye kuruldu |
| Atama | `assign TASK-1 Backend --command "npm --prefix apps/backend test"` + `assign TASK-1 Tester ...` (aynı task_ref) |
| Uygulama | Backend kaydı `implemented` ile sonuçlandı |
| Doğrulama | Tester `finish 2 PASS` — **komutu tracker kendisi çalıştırdı**: exit 0, 11/11 test geçti |
| Yayılım | Backend kaydı otomatik `PASS` ("via Tester #2") |
| Mock denetimi | `grep -ricE "jest\.mock\|sinon\|mock\(\|stub"` → 0 eşleşme; her test gerçek SQLite dosyası oluşturdu |

Aynı oturumda negatif yollar da doğrulandı: uzman kaydında PASS reddi, `true` ile komut uydurma reddi, assign'da kayıtlı olmayan komut reddi, FAIL sonrası komut korunumu + retry taşıması, 3 deneme limiti sonrası insana dönme.

## Canlı ajan testi (gerçek OpenCode oturumu)

17 Aralık 2026'da DeveloperCore ajanı **gerçek bir OpenCode oturumunda** (`opencode run --agent DeveloperCore`) uçtan uca koştu — simülasyon değil:

| Adım | Canlı sonuç |
|---|---|
| Bağlam okuma | AGENTS.md + docs/requirements.md okundu, TASK-1 seçildi |
| Tracker kaydı | Ajan `track.mts assign` komutunu doğru sözdizimiyle kendisi kurdu (Backend #1 + Tester #2, `--command` ile) |
| Uygulama | Express 5 ESM app + gerçek supertest entegrasyon testi yazıldı (mock yok) |
| Kanıt zinciri | `finish 1 implemented` → `finish 2 PASS`: **tracker komutu kendisi çalıştırdı**, exit=0, Backend otomatik yayıldı |
| Dosya üretimi | TODO (işaretli) + STATUS + VERIFICATION + DONE şablonlardan üretildi |
| Model | `nvidia/nvidia/nemotron-3.5-super-vl-120b-a12b` (test günündeki model; 0.1.0'dan beri varsayılan `opencode/nemotron-3.5-super-vl-free`) |

Not: Ajan bu görevde işi subagent'lara devretmek yerine kendisi yaptı. Bu gözlemden sonra orkestratör politikası sıkılaştırıldı: orkestratör artık **asla kod yazamaz/düzenleyemez** — hem talimatında (orchestration-only policy) hem izinlerinde (shell catch-all deny + dar allow listesi; `.opencode/**` düzenleme yasağı) zorunludur; her uygulama ilgili uzmana devredilir ve orkestratör raporu bekler. `subagent` allow kurallarının 6 uzman için de tanımlı olduğu statik denetimle doğrulandı.

## Örnek oturum (gerçek çıktı)

Bir görevin uçtan uca akışı — aşağıdaki çıktılar gerçek test kayıtlarından (Users API projesi):

```bash
# 1. Orkestratör: uzman + Tester kaydı, doğrulama komutu atanırken kilitlenir
$ node .opencode/scripts/track.mts assign "TASK-1" Backend "implement Users API" --command "npm --prefix apps/backend test"
assigned: #1 Backend | TASK-1 | attempt 1
$ node .opencode/scripts/track.mts assign "TASK-1" Tester "verify TASK-1" --command "npm --prefix apps/backend test"
assigned: #2 Tester | TASK-1 | attempt 1

# 2. Uzman bitirir — PASS veremez, sadece 'implemented'
$ node .opencode/scripts/track.mts finish 1 implemented "Express 5 app; validation; error shape"
finished: #1 -> implemented (awaiting Tester verification)

# 3. Tester komutu yazar — tracker KENDİSİ çalıştırır
$ node .opencode/scripts/track.mts finish 2 PASS "true"        # uydurma komut reddedilir
ERROR: command mismatch. Recorded at assign time: 'npm --prefix apps/backend test'
$ node .opencode/scripts/track.mts finish 2 PASS
finished: #2 -> PASS (exit=0)
  linked: #1 (Backend) -> PASS          # uzman kaydı otomatik yayılır
```

Komut başarısız olsaydı (exit ≠ 0) tracker otomatik FAIL yazardı ve çıktıyı kanıt olarak kaydederek: `finished: #2 -> FAIL (command exited 254)`.

## Dürüst sınırlamalar

- **Windows betikleri** yalnızca sözdizimi düzeyinde kontrol edildi; gerçek Windows'ta denenmedi
- **TokenEconomizer'ın OpenCode desteği** yukarı akışta experimental (1.19.5 ve 2.2.0'da test edilmiş; sizin sürümünüz daha yeniyse davranışı değişebilir)
- Doğrulamalar tek makine/tek oturumda yapıldı; bağımsız kullanıcı deneyimi henüz sınırlı
- Uçtan uca test tek bir mini projede (Users API, 11 test) yapıldı; büyük/kurumsal ölçek (paralel görevler, çok kullanıcılı akış, uzun süreli hafıza) henüz tasarım dışı
- Tester'ın shell izinleri test komutlarına kısıtlandı, ancak komut desenleriyle izin verme tam bir güvenlik sınırı değildir — kararlı bir ajan yine yöntem bulabilir
- Varsayılan modeller OpenCode ile birlikte gelen ücretsiz `opencode/*` modelleridir (orkestratör+Tester: `nemotron-3.5-super-vl-free`, uzmanlar: `deepseek-v4.1-flash-free`) — ücretsiz başlangıç noktasıdır; kritik işlerde `/install` ile erişilebilir en güçlü modellerin seçilmesi önerilir

## Lisans ve atıflar

Bu proje **MIT** lisanslıdır (kök `LICENSE`). `skills/` altındaki skill'ler kamuya açık skill koleksiyonlarından uyarlanmıştır; `frontend-design` ve `mcp-builder` Apache-2.0 lisanslı dosyalar içerir (`skills/*/LICENSE.txt`). [TokenEconomizer](https://github.com/microsoft/TokenEconomizer) (MIT, Microsoft) kurulum sırasında ayrıca klonlanır ve bağlanır.

---

# ENGLISH

## What is this?

DeveloperCore is an **agent orchestration package** for OpenCode. It has one job: drive a software project to completion against the acceptance criteria written in its docs, **with every step proven by command output**.

It splits the work into three roles:

- **DeveloperCore** (orchestrator) — plans, writes tasks, dispatches, reviews
- **Specialists** (Backend, Frontend, Database, Mobile, Security) — write the code
- **Tester** — writes and runs real tests; **cannot edit production code**

A task passes only when Tester produces command output. Claims are not accepted — this rule is enforced **in the tracker's code**, not just in the agent's prompt.

## What it does / doesn't

**Does:** manage the project from `AGENTS.md` + `docs/`; dispatch tasks with a full context package (subagents start fresh); demand evidence (PASS without `--evidence` is rejected, FAIL without a reason is rejected); log every assignment, transition and evidence to SQLite; resume from where it stopped (from records if trustworthy, otherwise by **auditing docs against the code line by line**); link the TokenEconomizer plugin during install (`--no-tokeneconomizer` to skip).

**Doesn't:** mark anything done without test sign-off; let subagents launch each other (single-direction chain); let the orchestrator write or edit code — every implementation is delegated to a specialist and the orchestrator waits for the report (its shell access is narrowed accordingly: tracker, read-only git, installer tooling); allow any agent to edit `.opencode/**` (agent definitions, `track.mts`, templates, commands are read-only for every agent, and the specialists have no `track.mts` access at all — the Tester only `finish/show/list/summary`); copy `tasks/` during install (created in-project); write `COMPLIANT` for "looks done" without evidence (`NOT_REVIEWED` instead).

## Agents

See the Turkish table above — the roster is identical: DeveloperCore (primary) + Backend / Frontend / Database / Mobile / Security / Tester (subagents), each with its required skill. Models resolve per user from `opencode models`.

**Bundled defaults are OpenCode's free `opencode/*` models** — they work out of the box with no API key: `opencode/nemotron-3.5-super-vl-free` for the verification chain (DeveloperCore + Tester) and `opencode/deepseek-v4.1-flash-free` for the specialists. If a bundled default is not available on a machine, the installer automatically picks an accessible model and warns.

**Two-model setup:** agents split into two groups, each with its own model at install time — **verification chain** (DeveloperCore + Tester: pick the strongest available model; the evidence chain's reliability depends on them) and **specialists** (Backend/Frontend/Database/Mobile/Security: a balanced model is fine — their output is proven by the Tester anyway). A single model for everything is also valid.

**Supported stacks (skill-based discipline):** Node.js/Express/TypeScript/Prisma (`backend-dev-guidelines`), **Go** (`go-backend`), **Rust** (`rust-backend`), **React** (`react-frontend`), **Vue 3** (`vue-frontend`), **Next.js** (`nextjs-fullstack`), **TypeScript strict** (`typescript`), **React Native CLI/Expo** (`react-native-best-practices`). The project's `AGENTS.md` declares the stack; the matching stack skill's rules and verification commands are **binding**. In existing projects the rule inverts: the project's own established conventions win over skill defaults — skills are the quality baseline, not a mold. The orchestrator detects the stack at startup from project files (`go.mod`, `Cargo.toml`, `package.json`, `next.config.*`…).

## Installation

**One prompt (works on any machine):** open the target project in OpenCode and paste:

> Install DeveloperCore. Source: GitHub — https://github.com/ysf-bkr/DeveloperCore.git. Steps: (1) verify you are in the project root, (2) download and run the installer: `curl -sL https://raw.githubusercontent.com/ysf-bkr/DeveloperCore/main/install.py -o /tmp/dc-install.py && python3 /tmp/dc-install.py --repo-url https://github.com/ysf-bkr/DeveloperCore.git` (no Python: `curl -sL https://raw.githubusercontent.com/ysf-bkr/DeveloperCore/main/install.sh -o /tmp/dc-install.sh && bash /tmp/dc-install.sh --repo-url https://github.com/ysf-bkr/DeveloperCore.git`), (3) verify from the output that 7 agents, 15 skills, instructions, templates, 7 slash commands, track.mts and the TokenEconomizer plugin were installed, (4) check that `opencode.json` got `instructions`/`commands` added while existing settings were preserved, (5) show `opencode models` and ask for model choices per agent group (orchestrator+Tester, specialists), (6) run `opencode service restart` and summarize.

If you have a local clone, you can use it in step 2 instead: `bash <local-dir>/install.sh`.

**Manual:**

| Platform | Command |
|---|---|
| macOS / Linux | `curl -sL https://raw.githubusercontent.com/ysf-bkr/DeveloperCore/main/install.sh -o /tmp/dc-install.sh && bash /tmp/dc-install.sh` |
| Windows (CMD) | `git clone https://github.com/ysf-bkr/DeveloperCore.git && cd DeveloperCore && install.bat` |
| Windows (PowerShell) | `git clone https://github.com/ysf-bkr/DeveloperCore.git && cd DeveloperCore && powershell -ExecutionPolicy Bypass -File install.ps1` |
| Python (any OS) | `python3 install.py --repo-url https://github.com/ysf-bkr/DeveloperCore.git` (after cloning, or pipe from the raw URL) |

**No Python needed:** the shell fallback uses bash + Node.js for the JSON merge; PowerShell uses native `ConvertFrom-Json`. OpenCode ships with Node, so macOS/Linux installs work without Python (dynamic model resolution needs Python).

**TokenEconomizer:** Microsoft's MIT-licensed cost-control plugin (18–31% lower cost on SWE-Bench) is cloned to `~/TokenEconomizer` and linked into `~/.config/opencode/plugins/`. Disable with `--no-tokeneconomizer`. Upstream marks OpenCode support as *experimental*.

## Evidence-based task tracking

Every subagent assignment lands in `.opencode/tasks.db` — agent, task, status, **evidence**, criteria, attempt number, append-only history.

**Enforced rules (in tracker code):**
- `PASS` exists only on **Tester records**; the verification command is **recorded at assign time** (`--command`) and the tracker **runs that exact command itself** — no exit code 0, no PASS; an ad-hoc command (e.g. `true`) is rejected as a mismatch
- Specialist records end in `implemented`; only records that actually reached `implemented` are marked PASS automatically when the Tester record passes ("via Tester #id" — the specialist's own note is preserved); a record still `assigned`/`running` is never marked PASS and the orchestrator is told
- `FAIL` requires a concrete reason; an already-FAIL record cannot be FAILed again without `retry` (the previous reason is never overwritten); retries are separate records; **max 3 attempts per (task id, agent)** — then it stops and escalates to the user
- The task id (`task_ref`) is the TODO item's **stable id** (`TASK-N`), used verbatim in every assign — rewording it resets the attempt counter

Slash commands: `/tasks`, `/task-add`, `/task-filter`, `/task-show`, `/task-finish <id> PASS "<command>"` (tracker executes it), `/task-finish <id> FAIL "<reason>"`, `/task-retry`, plus `/security-scan` (optional static scan — see below). Manual: `node .opencode/scripts/track.mts …`; env overrides: `DEVELOPERCORE_TRACK_DB`, `DEVELOPERCORE_CMD_TIMEOUT`, `DEVELOPERCORE_MAX_ATTEMPTS`.

## Security scan (optional)

The `security-monitor` skill and `/security-scan` command look for common dangerous patterns in code (zero dependencies, Node only): string-built SQL queries (SQLi), `eval`/`new Function`, hardcoded secret-looking strings, interpolation inside `exec*`, `innerHTML`/`dangerouslySetInnerHTML` (XSS), weak hashes (md5/sha1). Usable as a tracker gate (`--command "node .opencode/scripts/security-check.mts src"` → exit 0 required for PASS). Honest limit: coarse pattern filter — no taint analysis, no dependency audit (run `npm audit` separately), no secrets-history scanning. A clean scan does not mean "secure".

## Resume behavior

Trustworthy records → continue from `STATUS.md` + first unchecked TODO item (re-verify if newer commits exist). Empty records but existing code → gap analysis: every acceptance criterion is classified (`COMPLIANT`, `PARTIALLY_COMPLIANT`, `NOT_IMPLEMENTED`, `NON_COMPLIANT`, `NOT_REVIEWED`, `BLOCKED`, `AMBIGUOUS`, `VERIFIED_AFTER_FIX`) and missing work becomes TODO tasks. New project → questions, numbered docs, single `AGENTS.md` rule file (`apps/` monorepo).

## Proven end-to-end

Validated 2026-12-17 on a real mini project (Users API: Express 5 + `node:sqlite`, real SQLite file per test, mocks forbidden by AGENTS.md rule): Backend record `implemented` → Tester `finish PASS` (the tracker itself ran the recorded command, exit 0, 11/11 tests) → Backend auto-propagated to `PASS`. Negative paths verified too: specialist-PASS rejection, ad-hoc/`true` command rejection, missing-command rejection, command preservation across FAIL+retry, attempt-limit escalation. See the Turkish section for the full evidence table.

## Live agent test (real OpenCode session)

On 2026-12-17 the DeveloperCore agent ran the full flow in a **real OpenCode session** (`opencode run --agent DeveloperCore`) — not a simulation: it read AGENTS.md + docs, picked TASK-1 from tasks/TODO.md, opened both tracker records itself with correct `track.mts` syntax (`--command` locked at assign time), wrote an Express 5 ESM app + real supertest integration test (no mocks), recorded `finish 1 implemented` → `finish 2 PASS` (the tracker executed the command itself, exit 0, Backend auto-propagated), and generated TODO/STATUS/VERIFICATION/DONE from the bundled templates. Model: `nvidia/nvidia/nemotron-3.5-super-vl-120b-a12b` (the model configured that day; bundled defaults have been OpenCode free models since 0.1.0). Note: the agent implemented the work itself instead of delegating to subagents. The orchestrator policy was tightened after this observation: the orchestrator can **never write or edit code** — enforced both in its instructions (orchestration-only policy) and its permissions (shell catch-all deny with a narrow allow list; `.opencode/**` edit denied). Every implementation is delegated to the matching specialist and the orchestrator waits for the report. `subagent` allow rules for all 6 specialists were verified by static audit against the OpenCode V2 docs.

## Sample session (real output)

The full flow of one task — outputs below are from real test records (Users API project):

```bash
# 1. Orchestrator: specialist + Tester records; the verification command is locked at assign time
$ node .opencode/scripts/track.mts assign "TASK-1" Backend "implement Users API" --command "npm --prefix apps/backend test"
assigned: #1 Backend | TASK-1 | attempt 1
$ node .opencode/scripts/track.mts assign "TASK-1" Tester "verify TASK-1" --command "npm --prefix apps/backend test"
assigned: #2 Tester | TASK-1 | attempt 1

# 2. Specialist finishes — cannot claim PASS, only 'implemented'
$ node .opencode/scripts/track.mts finish 1 implemented "Express 5 app; validation; error shape"
finished: #1 -> implemented (awaiting Tester verification)

# 3. Tester records the result — the tracker runs the command ITSELF
$ node .opencode/scripts/track.mts finish 2 PASS "true"        # ad-hoc command rejected
ERROR: command mismatch. Recorded at assign time: 'npm --prefix apps/backend test'
$ node .opencode/scripts/track.mts finish 2 PASS
finished: #2 -> PASS (exit=0)
  linked: #1 (Backend) -> PASS          # specialist record auto-propagates
```

If the command failed (exit ≠ 0) the tracker would record FAIL automatically with the output as evidence. See the Turkish section for the full evidence table.

## Honest limitations

- Windows scripts: syntax-checked only, never run on real Windows
- TokenEconomizer's OpenCode support is upstream-experimental
- `track.mts` needs Node >= 22.5 (`node:sqlite`) — always present alongside OpenCode
- Default models are OpenCode's free `opencode/*` models (`nemotron-3.5-super-vl-free` for orchestrator+Tester, `deepseek-v4.1-flash-free` for specialists) — a free starting point; for critical work pick the strongest available models via `/install`
- All validation happened on one machine/session; independent-user experience is limited