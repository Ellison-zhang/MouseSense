cask "mousesense" do
  version "1.2.0"
  sha256 "c78cd75b850d136aa91c53c3a74f5750b701ab54051e3228d5b60380ff042668"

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
