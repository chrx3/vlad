cask "vlad" do
  version "0.4.0"
  sha256 "8f8e1ad0028d3f3f3d7bb469f07afc648ed150d95ef2576c15ae0ceecaff0745"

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
