#!/bin/bash
# Opens the simulator build on an iPad and an iPhone, takes pictures and shows the end of its log.
cd "$(dirname "$0")/out"; mkdir -p shots
pick() { xcrun simctl list devices available | grep "$1" | head -1 | grep -oE '[0-9A-F-]{36}'; }
bad=0
for kind in "iPad Pro 11" "iPhone 17 Pro ("; do
	id=$(pick "$kind"); name=$(echo "$kind" | cut -d' ' -f1); echo "$name $id"
	xcrun simctl boot "$id"; xcrun simctl bootstatus "$id" -b >/dev/null
	xcrun simctl install "$id" GoPad.app
	xcrun simctl launch "$id" org.gopad.editor; sleep 12; xcrun simctl io "$id" screenshot --type=png "shots/$name-projects.png" # your projects
	xcrun simctl terminate "$id" org.gopad.editor; sleep 2
	xcrun simctl launch "$id" org.gopad.editor --gopad-open Island --gopad-autoplay; sleep 4; xcrun simctl io "$id" screenshot --type=png "shots/$name-loading.png"
	for t in 1 2 3 4; do sleep 30; xcrun simctl io "$id" screenshot --type=png "shots/$name-$t.png"; done
	log="$(xcrun simctl get_app_container "$id" org.gopad.editor data)/Documents/logs/gopad.log"
	cp "$log" "shots/$name.log" || echo "no log" > "shots/$name.log"
	xcrun simctl spawn "$id" launchctl list | grep -q org.gopad.editor && state="still open" || { state="CLOSED"; bad=1; }
	{ echo "$name: $state"; find ~/Library/Logs/DiagnosticReports -name 'GoPad*' -newer "$log" 2>/dev/null | head -1 | xargs -I{} head -c 6000 {}; } > "shots/$name.state"
	python3 ../errors.py "$name" "^(?=.)" "shots/$name.state" "shots/$name.log"
	for t in projects loading 2 4; do
		sips -s format jpeg -s formatOptions 40 -Z 760 "shots/$name-$t.png" --out small.jpg >/dev/null
		echo "::notice title=$name picture $t::$(base64 < small.jpg | tr -d '\n')"
	done
	xcrun simctl shutdown "$id"
done
exit $bad
