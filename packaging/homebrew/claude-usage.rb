# Template for abidino/homebrew-tap; the release workflow fills in @VERSION@ and @SHA256@.
cask "claude-usage" do
  version "@VERSION@"
  sha256 "@SHA256@"

  url "https://github.com/abidino/claude-usage/releases/download/v#{version}/Claude-Usage-#{version}.zip"
  name "Claude Usage"
  desc "Menu bar app that shows Claude Code tokens and cost per app"
  homepage "https://github.com/abidino/claude-usage"

  livecheck do
    url :url
    strategy :github_latest
  end

  auto_updates true
  depends_on macos: ">= :sonoma"

  app "Claude Usage.app"

  # The app is not notarized by Apple; without this macOS would block the first launch.
  postflight do
    system_command "/usr/bin/xattr", args: ["-dr", "com.apple.quarantine", "#{appdir}/Claude Usage.app"]
  end

  zap trash: [
    "~/Library/Application Support/ClaudeUsage",
    "~/Library/Preferences/io.github.abidino.claude-usage.plist",
  ]
end
