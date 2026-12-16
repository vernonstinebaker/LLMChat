IOS_SIM ?= $(shell xcrun simctl list devices available | grep -q "iPhone 18 Pro Max (" && echo "iPhone 18 Pro Max" || (xcrun simctl list devices available | grep -q "iPhone 17 Pro Max (" && echo "iPhone 17 Pro Max" || xcrun simctl list devices available | sed -n 's/^[[:space:]]*\(iPhone[^(]*\) (.*/\1/p' | head -n 1 | xargs))

.PHONY: lint check test test-mac test-ios test-ui dead-code

lint:
	swiftlint --strict
	swiftformat --lint LLMChatKit/Sources LLMChatApp

check:
	xcodebuild build -project LLMChat.xcodeproj -scheme LLMChat-Mac -destination 'platform=macOS' -quiet
	xcodebuild build -project LLMChat.xcodeproj -scheme LLMChat -destination 'platform=iOS Simulator,name=$(IOS_SIM)' -quiet

test-mac:
	xcodebuild test -project LLMChat.xcodeproj -scheme LLMChat-Mac -destination 'platform=macOS' -skip-testing:LLMChatMacUITests

test-ios:
	xcodebuild test -project LLMChat.xcodeproj -scheme LLMChat -destination 'platform=iOS Simulator,name=$(IOS_SIM)' -skip-testing:LLMChatUITests

test-ui:
	xcodebuild test -project LLMChat.xcodeproj -scheme LLMChat -destination 'platform=iOS Simulator,name=$(IOS_SIM)' -only-testing:LLMChatUITests

test: test-mac test-ios

dead-code:
	./Scripts/periphery-isolated.sh
