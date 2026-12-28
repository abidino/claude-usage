# Claude Usage

**See what Claude Code costs you, per app, per day, live in your menu bar.**
A native macOS app (SwiftUI, under 1 MB, 0% CPU when idle) that reads your local Claude Code transcripts and
turns them into tokens and dollars: T3 Code, the Agent SDK apps you run, the terminal, VS Code, all in one place.

![Claude Usage dashboard](docs/screenshot-light.png)

<sub>Screenshot made with `--demo` data.</sub>

## Why

Every tool that runs Claude Code shows you its own slice, if anything. Your company budget does not care which
app spent it. Claude Usage reads `~/.claude/projects/**/*.jsonl`, where Claude Code records the `usage` of every
API call together with the app that made it (`entrypoint`), and shows the whole picture.

## Features

- **Today, 7, 14, 30 days, this month or any range**; an hourly chart for a single day
- **Per app**: spend, tokens, output tokens, calls and cost per million tokens; rename apps as you call them
  (an Agent SDK app can show up as "Release Bot", say)
- **This month, apart from the filters**: a side pane with your monthly limit (set your own), a request threshold
  below it, the pace of the last 7 days and the date you will hit the threshold, so you can ask for more before
  you are cut off; today and the last hour sit right under it
- **Notifications** at the threshold and at the limit; this month's spend in the menu bar
- **Token types**: how much went to input, cache writes, cache reads and output
- **Projects and models**: the most expensive working folders (git worktrees show their branch) and models
- **English and Turkish**, light and dark
- **Keeps history**: Claude Code deletes transcripts after 30 days; the app keeps every call it saw in its own ledger
- **Prices stay current**: once a day the app downloads [LiteLLM's public price list](https://github.com/BerriAI/litellm/blob/main/model_prices_and_context_window.json)
  and reprices your whole history with it; the list built into the app is the fallback
- **Private**: your transcripts never leave your Mac; the price list download is the only network request
  (Settings → Update prices daily turns it off)

## Behind a LiteLLM gateway

If your Claude traffic goes through a [LiteLLM](https://github.com/BerriAI/litellm) proxy with a budget, the proxy
counts a few percent more than the transcripts show (background requests and interrupted streams are billed but
not written down). When the proxy refuses a request with `Budget has been exceeded! ... Current cost: X, Max budget: Y`,
that answer lands in a transcript. Claude Usage keeps it as an anchor:

- estimate = latest anchor this month + local spend since then × gap
- gap = what the gateway counted / what the transcripts show, between the last two anchors

Turn it on in Settings → Budget → Advanced. It is off by default, so everyone else sees plain transcript totals.

## Install

Requires macOS 14 or later, Apple Silicon or Intel.

**Homebrew**

```sh
brew install --cask abidino/tap/claude-usage
```

**Download**: get `Claude-Usage-<version>.zip` from [Releases](https://github.com/abidino/claude-usage/releases/latest),
unzip and move `Claude Usage.app` to Applications. The app is not notarized by Apple, so macOS asks before the
first launch: right-click the app → **Open** → **Open** (or `xattr -dr com.apple.quarantine "/Applications/Claude Usage.app"`).

**From source** (needs Xcode; SwiftUI's macro plugins ship with Xcode, not the Command Line Tools):

```sh
git clone https://github.com/abidino/claude-usage.git && cd claude-usage
scripts/build-app.sh --install     # builds, copies to /Applications and opens it
.build/release/ClaudeUsage --demo  # or try it with made-up data
```

### Updates

The app checks for a new version once a day and offers to install it in place
([Sparkle](https://sparkle-project.org), every update verified against the signing key built into the app).
Your limit, app names, language and history are kept. Settings → General has **Check for Updates…** and the
automatic check switch. Homebrew users can also `brew upgrade`.

## How costs are computed

Each call is priced by its model: input, 5-minute and 1-hour cache writes, cache reads, output, prompt-length tiers
(Haiku 5.5 above 100K tokens), fast mode, US-only inference and web search.

1. **LiteLLM's price list**, downloaded at most once a day and cached in `~/Library/Application Support/ClaudeUsage/prices.json`.
   It is community maintained and usually lists a new model within days.
2. **The list built into the app** ([`Pricing.swift`](Sources/ClaudeUsage/Pricing.swift), Claude API list prices)
   when the download is off, fails, or lacks a model.
3. Unknown models fall back to their family's newest price and are marked `≈`.

The ledger keeps raw token counts, not dollars, so when prices change your history is repriced too. Your invoice can
still differ: discounts, contracts, or a gateway with its own price list.

The app refreshes on launch, every 15 minutes, when the window opens and from the refresh button, reading only
what was appended since the last time.

## Command line

```sh
ClaudeUsage --snapshot out.png [--demo] [--dark] [--lang en|tr] [--range today|d7|d14|d30|month] [--tokens]
```

renders the dashboard to a PNG and exits.

## Releasing

1. Add a `## [1.2.0] - YYYY-MM-DD` section to [CHANGELOG.md](CHANGELOG.md) and commit.
2. `scripts/release.sh 1.2.0`, then `git push origin main v1.2.0`.

The [release workflow](.github/workflows/release.yml) builds the universal app, signs the update, publishes the
GitHub release with the zip and `appcast.xml`, and bumps the cask in
[abidino/homebrew-tap](https://github.com/abidino/homebrew-tap). It needs two repository secrets:
`SPARKLE_PRIVATE_KEY` (the EdDSA key from Sparkle's `generate_keys -x`) and `HOMEBREW_TAP_TOKEN`
(a token that can push to the tap; without it the cask step is skipped).

---

## Türkçe

Claude Code'un sana kaça mal olduğunu uygulama uygulama, gün gün ve menü çubuğunda canlı gösteren native bir
macOS uygulaması. Yerel Claude Code kayıtlarını (`~/.claude/projects`) okur; T3 Code, Agent SDK ile çalışan
uygulamalar, terminal ve VS Code kullanımını token ve dolar olarak tek yerde toplar. Ağa hiç bağlanmaz.

- Bugün / 7 / 14 / 30 gün / bu ay / özel aralık; tek gün için saatlik grafik
- Uygulamalara göre harcama, token ve 1M token başına maliyet; uygulamalara istediğin adı verebilirsin
- Filtrelerden bağımsız "Bu ay" paneli: kendi belirlediğin aylık limit, limitin altındaki talep eşiği, son 7 günün
  hızı ve eşiğe ulaşacağın tarih; altında bugün ve son 1 saat
- Eşikte ve limitte bildirim; menü çubuğunda bu ayki harcama
- LiteLLM gateway arkasındaysan isteğe bağlı düzeltme: gateway'in "Budget has been exceeded" cevaplarındaki
  sayımı kullanır (Ayarlar → Bütçe → Gelişmiş, varsayılan kapalı)
- Fiyatlar her gün LiteLLM'in açık listesinden güncellenir, geçmiş de yeni fiyatla hesaplanır; kayıtların
  bilgisayardan çıkmaz (Ayarlar'dan kapatılabilir)
- İngilizce ve Türkçe arayüz (Ayarlar → Dil)
- İndirilen hazır sürüm Apple tarafından onaylı olmadığı için ilk açılışta sağ tık → Aç demen yeterli

Kurulum: `brew install --cask abidino/tap/claude-usage` ya da [Releases](https://github.com/abidino/claude-usage/releases/latest)
sayfasından zip'i indir (ilk açılışta sağ tık → Aç). Uygulama günde bir kez yeni sürümü denetler ve kendini
günceller; limitin, uygulama adların, dil seçimin ve geçmişin korunur.

![Türkçe arayüz](docs/screenshot-tr.png)

---

MIT License. Not affiliated with Anthropic. "Claude" is a trademark of Anthropic.
