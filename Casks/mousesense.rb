cask "mousesense" do
  version "1.1.0"
  sha256 "ed18f0da3fbc4776904309774757c7d10fb1ff4a70edd18fc50de62d7ebb8faf"

  url "https://github.com/Ellison-zhang/MouseSense/releases/download/v#{version}/MouseSense-v#{version}-universal.zip"
  name "MouseSense"
  desc "Lightweight native macOS menu bar utility for mouse sensitivity and acceleration"
  homepage "https://github.com/Ellison-zhang/MouseSense"

  depends_on macos: ">= :sonoma"

  app "MouseSense.app"

  postflight do
    system_command "/usr/bin/xattr",
                   args: ["-cr", "#{appdir}/MouseSense.app"],
                   sudo: false
  end

  uninstall launchctl: "com.mousesense.app",
            quit:      "com.mousesense.app"

  zap trash: [
    "~/Library/LaunchAgents/com.mousesense.app.plist",
    "~/Library/Preferences/com.mousesense.app.plist"
  ]
end
