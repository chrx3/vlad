cask "vlad" do
  version "0.4.3"
  sha256 "b137be1540b93c1807e3ed2a1120e7b91062e87ae5bcd54e5d036e15163316cf"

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
