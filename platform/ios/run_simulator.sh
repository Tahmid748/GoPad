#!/bin/bash
# Opens the simulator build on an iPad and an iPhone, takes pictures and shows the end of its log.
cd "$(dirname "$0")/out"
mkdir -p shots
pick() { xcrun simctl list devices available | grep "$1" | head -1 | grep -oE '[0-9A-F-]{36}'; }
bad=0
for kind in "iPad Pro 11" "iPhone 17 Pro ("; do
	id=$(pick "$kind")
	name=$(echo "$kind" | cut -d' ' -f1)
	echo "$name $id"
	xcrun simctl boot "$id"
	xcrun simctl bootstatus "$id" -b >/dev/null
	xcrun simctl install "$id" GoPad.app
	xcrun simctl launch "$id" org.gopad.editor
	for t in $(seq 60); do # GitHub's Intel Macs are slow at this
		sleep 3
		docs="$(xcrun simctl get_app_container "$id" org.gopad.editor data)/Documents"
		[ -f "$docs/Island/project.godot" ] && break
	done
	sleep 12
	xcrun simctl io "$id" screenshot --type=png "shots/$name-projects.png" # your projects
	xcrun simctl terminate "$id" org.gopad.editor
	sleep 2
	(cd "$docs" && zip -qr zipped.zip Island -x '*/.godot/*') # a project ZIP opens as a second project
	xcrun simctl launch "$id" org.gopad.editor --gopad-zip zipped.zip
	for t in $(seq 60); do
		sleep 3
		[ -d "$docs/Island 2" ] && break
	done
	xcrun simctl io "$id" screenshot --type=png "shots/$name-zip.png"
	if diff -r "$docs/Island/scripts" "$docs/Island 2/scripts" >"shots/$name-zip.txt" 2>&1; then
		echo "Opened a project ZIP"
	else
		echo "::error::$name: the project ZIP didn't open"
		python3 ../annotate_errors.py "$name ZIP" "^(?=.)" "shots/$name-zip.txt"
		bad=1
	fi
	xcrun simctl terminate "$id" org.gopad.editor
	sleep 2
	rm -rf "$docs/Island 2" "$docs/zipped.zip"
	xcrun simctl launch "$id" org.gopad.editor --gopad-kinds
	sleep 7
	xcrun simctl io "$id" screenshot --type=png "shots/$name-new.png"
	xcrun simctl terminate "$id" org.gopad.editor
	sleep 2
	xcrun simctl launch "$id" org.gopad.editor --gopad-open Island --gopad-autoplay
	sleep 4
	xcrun simctl io "$id" screenshot --type=png "shots/$name-loading.png"
	for t in 1 2 3 4; do
		sleep 30
		xcrun simctl io "$id" screenshot --type=png "shots/$name-$t.png"
	done
	log="$(xcrun simctl get_app_container "$id" org.gopad.editor data)/Documents/logs/gopad.log"
	cp "$log" "shots/$name.log" || echo "no log" >"shots/$name.log"
	xcrun simctl spawn "$id" launchctl list | grep -q org.gopad.editor && state="still open" || {
		state="CLOSED"
		bad=1
	}
	crash="$(find ~/Library/Logs/DiagnosticReports -name 'GoPad*' -newer "shots/$name-projects.png" 2>/dev/null | head -1)"
	{
		echo "$name: $state"
		[ -n "$crash" ] && python3 ../summarize_crash.py "$crash"
	} >"shots/$name.state"
	grep -vE '^ *[0-9]+: ' "shots/$name.log" >"shots/$name.short" # not the drawing code Godot lists when it can't use it
	MOST=4 python3 ../annotate_errors.py "$name" "^(?=.)" "shots/$name.state" "shots/$name.short"
	if [ "$name" = iPad ]; then # makes a game of every kind, with real downloads
		xcrun simctl terminate "$id" org.gopad.editor
		docs="$(xcrun simctl get_app_container "$id" org.gopad.editor data)/Documents"
		mkdir -p "$docs/Island/tests"
		cp ../try_exports.gd "$docs/Island/tests/test_exports.gd"
		xcrun simctl launch "$id" org.gopad.editor --gopad-open Island --gopad-test --exports
		for t in $(seq 150); do
			sleep 10
			grep -q "EXPORTS DONE" "$docs/logs/gopad.log" && break
		done
		xcrun simctl io "$id" screenshot --type=png "shots/$name-exports.png"
		grep "EXPORT" "$docs/logs/gopad.log" >"shots/$name-exports.txt"
		[ "$(grep -c " made " "shots/$name-exports.txt")" = 6 ] || {
			echo "::error::$name: an export didn't work"
			bad=1
		}
		python3 ../annotate_errors.py "$name exports" "^(?=.)" "shots/$name-exports.txt"
	fi
	xcrun simctl shutdown "$id"
done
exit $bad
