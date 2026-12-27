# Example output: the Checkout module of ShopApp

A real run of swift-coverage over the whole `Checkout` feature module of ShopApp, an iOS app built
as a set of feature modules. It shows what a report looks like when a module has a respectable
test suite but untested decisions are hiding in it. Paths are shown relative to the ShopApp repo
root.

## Result

39 logic units, 98 required decisions, **86 covered (87.8%), 12 uncovered**.

## The commands

The usual way to run it is one command, which runs the tests and checks the result:

```sh
swift-coverage . \
  --scheme CheckoutTests \
  --destination 'platform=iOS Simulator,name=iPhone 17,OS=27.2' \
  --include 'Features/Checkout/**' \
  --exclude 'Features/*/App/**' \
  --derived-data-path .build/swift-coverage-CheckoutTests
```

In this case 24 snapshot tests failed on the machine used, so the tool stopped with exit code 2
before it could report ("Tests failed (or the build failed) before coverage could be checked").
Xcode had still written the coverage data for that run, so the report below was produced from it
in two steps: export the coverage data, then check it with `--skip-tests`.

```sh
# 1. Export region-level coverage from the run's profile data.
DD=.build/swift-coverage-CheckoutTests
PROFDATA=$(ls -t $DD/Build/ProfileData/*/Coverage.profdata | head -1)
PRODUCTS=$DD/Build/Products/Debug-iphonesimulator
OBJECTS=(); for o in "$PRODUCTS"/*.o; do OBJECTS+=(-object "$o"); done
xcrun llvm-cov export -format=text -instr-profile="$PROFDATA" \
  "$PRODUCTS/CheckoutTests.xctest/CheckoutTests" "${OBJECTS[@]}" > checkout-export.json

# 2. Check it, without re-running the tests and without failing the command.
swift-coverage . \
  --skip-tests --coverage-json checkout-export.json \
  --include 'Features/Checkout/**' \
  --exclude 'Features/*/App/**' \
  --no-fail
```

If your tests pass, you only need the first command. See
[how-xcode-coverage-works.md](how-xcode-coverage-works.md) for what these files are.

## Output

```
swift-coverage: 39 logic unit(s), 98 required branch(es)
✘ 86/98 required branches covered (87.8%)

Uncovered logic paths:
  Features/Checkout/Framework/Sources/CheckoutModel.swift:352  CheckoutModel.updateQuantity  guard let index = cart.firstIndex(where: { $0.id == item.id }) else  [high confidence: region [352:77–352:87] matches this branch exactly, executed 0 times]
  Features/Checkout/Framework/Sources/Models/CheckoutModels.swift:19  PaymentMethod.icon  case .bizum  [medium confidence: inferred from enclosing region [19:9–19:42] (branch span is [19:27–19:42]), executed 0 times]
  Features/Checkout/Framework/Sources/Screens/AddressFormView.swift:11  AddressFormView.body  if model.savedAddresses.isEmpty  [high confidence: region [11:45–13:14] matches this branch exactly, executed 0 times]
  Features/Checkout/Framework/Sources/Screens/AddressFormView.swift:68  AddressFormView.addressList  if filteredAddresses.isEmpty  [high confidence: region [68:46–70:18] matches this branch exactly, executed 0 times]
  Features/Checkout/Framework/Sources/Screens/AddressFormView.swift:92  AddressFormView.searchField  if !searchText.isEmpty  [high confidence: region [92:36–100:14] matches this branch exactly, executed 0 times]
  Features/Checkout/Framework/Sources/Screens/AddressFormView.swift:115  AddressFormView.continueButton  if let address = model.selectedAddress  [high confidence: region [115:56–117:18] matches this branch exactly, executed 0 times]
  Features/Checkout/Framework/Sources/Screens/CartView.swift:124  CheckoutPriceText.body  ?? fallback  [high confidence: region [124:67–124:69] matches this branch exactly, executed 0 times]
  Features/Checkout/Framework/Sources/Screens/OrderOptionsView.swift:112  OrderOptionsView.guaranteeSection  ?: then  [high confidence: region [112:51–112:74] matches this branch exactly, executed 0 times]
  Features/Checkout/Framework/Sources/Screens/OrderOptionsView.swift:113  OrderOptionsView.guaranteeSection  ?: then  [high confidence: region [113:54–113:69] matches this branch exactly, executed 0 times]
  Features/Checkout/Framework/Sources/Screens/OrderOptionsView.swift:130  OrderOptionsView.orderSummarySection  if model.guaranteeCost > 0  [high confidence: region [130:40–132:14] matches this branch exactly, executed 0 times]
  Features/Checkout/Framework/Sources/Screens/PaymentEntryView.swift:46  PaymentEntryView.body  if isSubmitting  [high confidence: region [46:33–48:18] matches this branch exactly, executed 0 times]
  Features/Checkout/Testing/Sources/StubCheckoutRepository.swift:38  StubCheckoutRepository.placeOrder  ?: then  [high confidence: region [38:105–38:108] matches this branch exactly, executed 0 times]

12 uncovered logic path(s). Add a test that reaches each one, or annotate it with `// swift-coverage:ignore-branch` (or `// swift-coverage:ignore` for a whole declaration) if it's intentionally untested.
```

## Reading it

Each line is `file:line  function  decision  [confidence: evidence]`.

| Area | Where | Untested decision |
|---|---|---|
| Model logic | `CheckoutModel.swift:352` | `updateQuantity`: the `guard` failure when the item isn't in the cart |
| | `CheckoutModels.swift:19` | `PaymentMethod.icon`: `case .bizum` |
| Address screen | `AddressFormView.swift:11` | no saved addresses |
| | `AddressFormView.swift:68` | filtered address list is empty |
| | `AddressFormView.swift:92` | search text is not empty |
| | `AddressFormView.swift:115` | Continue button when an address is selected |
| Other views | `CartView.swift:124` | `??` fallback in `CheckoutPriceText` |
| | `OrderOptionsView.swift:112`, `:113` | both sides of the guarantee ternary |
| | `OrderOptionsView.swift:130` | `guaranteeCost > 0` in the order summary |
| | `PaymentEntryView.swift:46` | `isSubmitting` state |
| Test support | `StubCheckoutRepository.swift:38` | a ternary in the stub's `placeOrder` |

All are `high` confidence except `PaymentMethod.icon`'s `case .bizum`, which is `medium`: a
`switch` case's region starts at the `case` label, so it can never be an exact match (see
[SEMANTICS.md](../SEMANTICS.md)).
