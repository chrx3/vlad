cask "vlad" do
  version "0.6.1"
  sha256 "1251e7f74d726de3a9bb9ef36b4b1a90ff2ad589f4b49511b5974f3fb67c4b6c"

  url "https://github.com/chrx3/vlad/releases/download/v#{version}/Vlad_#{version}_arm64.dmg"
  name "Vlad"
  desc "Clipboard history in a Liquid Glass island"
  homepage "https://github.com/chrx3/vlad"

  livecheck do
    url :url
    strategy :github_latest
  end

  depends_on arch: :arm64
  depends_on macos: :tahoe

  app "Vlad.app"

  # The app is not notarized: without this Gatekeeper blocks it.
  postflight_steps do
    run "/usr/bin/xattr", args: ["-dr", "com.apple.quarantine", "{{appdir}}/Vlad.app"]
  end

  uninstall quit: "com.chrsx3.vlad"

  zap trash: [
    "~/Library/Application Support/Vlad",
    "~/Library/Logs/Vlad.log",
  ]
end
