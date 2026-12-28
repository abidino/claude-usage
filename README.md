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
- **Monthly budget card**: limit, a request threshold below it, the pace of the last 7 days and the date you will
  hit the threshold, so you can ask for more before you are cut off
- **Notifications** at the threshold and at the limit; this month's spend in the menu bar
- **Token types**: how much went to input, cache writes, cache reads and output
- **Projects and models**: the most expensive working folders (git worktrees show their branch) and models
- **English and Turkish**, light and dark
- **Keeps history**: Claude Code deletes transcripts after 30 days; the app keeps every call it saw in its own ledger
- **Private**: reads local files only and makes no network requests

## Behind a LiteLLM gateway

If your Claude traffic goes through a [LiteLLM](https://github.com/BerriAI/litellm) proxy with a budget, the proxy
counts a few percent more than the transcripts show (background requests and interrupted streams are billed but
not written down). When the proxy refuses a request with `Budget has been exceeded! ... Current cost: X, Max budget: Y`,
that answer lands in a transcript. Claude Usage keeps it as an anchor:

- estimate = latest anchor this month + local spend since then × gap
- gap = what the gateway counted / what the transcripts show, between the last two anchors

So the budget card tracks the number your gateway enforces, and corrects itself every time you hit a limit.

## Install

Requires macOS 14 or later and Xcode (SwiftUI's macro plugins ship with Xcode, not with the Command Line Tools).

```sh
git clone https://github.com/abidino/claude-usage.git
cd claude-usage
scripts/build-app.sh --install   # builds, copies to /Applications/Claude Usage.app and opens it
```

`scripts/build-app.sh` alone leaves the app in `dist/`. Try it without any transcripts:

```sh
swift build -c release && .build/release/ClaudeUsage --demo
```

## How costs are computed

Each call is priced at the Claude API list price of its model (input, 5-minute and 1-hour cache writes, cache
reads, output, fast mode, US-only inference, web search). The table lives in
[`Pricing.swift`](Sources/ClaudeUsage/Pricing.swift); unknown future models fall back to their family's newest price
and are marked `≈`. Your invoice can differ: discounts, contracts, or a gateway with its own price list.

The app refreshes on launch, every 15 minutes, when the window opens and from the refresh button, reading only
what was appended since the last time.

## Command line

```sh
ClaudeUsage --snapshot out.png [--demo] [--dark] [--lang en|tr] [--range today|d7|d14|d30|month] [--tokens]
```

renders the dashboard to a PNG and exits.

---

## Türkçe

Claude Code'un sana kaça mal olduğunu uygulama uygulama, gün gün ve menü çubuğunda canlı gösteren native bir
macOS uygulaması. Yerel Claude Code kayıtlarını (`~/.claude/projects`) okur; T3 Code, Agent SDK ile çalışan
uygulamalar, terminal ve VS Code kullanımını token ve dolar olarak tek yerde toplar. Ağa hiç bağlanmaz.

- Bugün / 7 / 14 / 30 gün / bu ay / özel aralık; tek gün için saatlik grafik
- Uygulamalara göre harcama, token ve 1M token başına maliyet; uygulamalara istediğin adı verebilirsin
- Aylık bütçe kartı: limit, limitin altındaki talep eşiği, son 7 günün hızı ve eşiğe ulaşacağın tarih
- Eşikte ve limitte bildirim; menü çubuğunda bu ayki harcama
- LiteLLM gateway arkasındaysan, gateway'in "Budget has been exceeded" cevaplarındaki gerçek rakamı kullanarak
  gateway'in saydığını tahmin eder
- İngilizce ve Türkçe arayüz (Ayarlar → Dil)

Kurulum için yukarıdaki **Install** bölümüne bak.

![Türkçe arayüz](docs/screenshot-tr.png)

---

MIT License. Not affiliated with Anthropic. "Claude" is a trademark of Anthropic.
