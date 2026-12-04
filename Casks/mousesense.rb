cask "mousesense" do
  version "1.3.0"
  sha256 "a873ef7ba4b753453e982c15bd534b6273d759566f50af592eb02d384c89bcab"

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
