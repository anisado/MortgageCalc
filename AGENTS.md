# MortgageCalc

- Build: `xcodebuild -scheme MortgageCalc -destination 'generic/platform=iOS Simulator' build CODE_SIGNING_ALLOWED=NO`
- Test: `xcodebuild test -scheme MortgageCalc -destination 'platform=iOS Simulator,name=<installed simulator>' CODE_SIGNING_ALLOWED=NO`
- Engine tests live in `MortgageCalcTests/EngineTests.swift` (Swift Testing). The `*Engine.swift` files are pure math; add a test when changing them.
