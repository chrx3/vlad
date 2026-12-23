cask "vlad" do
  version "0.1.0"
  sha256 "4a0affdab8ba1e6589a6cf08e10d3043ebcc4886dcf8cd1e409787fbed99c4f0"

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

  # La app no está notarizada: sin esto Gatekeeper la bloquea al abrirla.
  postflight_steps do
    run "/usr/bin/xattr", args: ["-dr", "com.apple.quarantine", "Vlad.app"], base: :appdir
  end

  uninstall quit: "com.chrsx3.vlad"

  zap trash: [
    "~/Library/Application Support/Vlad",
    "~/Library/Logs/Vlad.log",
  ]
end
