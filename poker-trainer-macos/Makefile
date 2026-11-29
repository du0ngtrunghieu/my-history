.PHONY: build test app run clean

build:
	swift build

CLT_FW=/Library/Developer/CommandLineTools/Library/Developer/Frameworks
CLT_LIB=/Library/Developer/CommandLineTools/Library/Developer/usr/lib

test:
	swift test -Xswiftc -F -Xswiftc $(CLT_FW) -Xlinker -F -Xlinker $(CLT_FW) -Xlinker -rpath -Xlinker $(CLT_FW) -Xlinker -rpath -Xlinker $(CLT_LIB)

app:
	./scripts/build_app.sh

run: app
	open build/PokerTrainer.app

clean:
	swift package clean
	rm -rf build .build
