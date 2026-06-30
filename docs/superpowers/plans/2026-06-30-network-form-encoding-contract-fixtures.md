# Network Form Encoding Contract Fixtures Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Add shared iOS/Android contract coverage for form body encoding without changing production encoding behavior.

**Architecture:** Keep `RequestBody.form` / `RequestBody.Form` runtime code unchanged. Add one shared fixture file in `NetworkContractFixtures`, then make each platform prepare real POST endpoints through the public endpoint preparation path and compare the emitted body bytes against the fixture.

**Tech Stack:** Swift Package Manager/XCTest, Kotlin/JUnit/Gradle, shared JSON contract fixtures.

---

### Task 1: Shared Form Encoding Contract

**Files:**
- Create: `NetworkContractFixtures/form-encoding.json`
- Modify: `Packages/MavioNetwork/Tests/MavioNetworkTests/ContractFixtureLoader.swift`
- Create: `Packages/MavioNetwork/Tests/MavioNetworkTests/FormEncodingContractFixtureTests.swift`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/test/kotlin/com/mavio/network/ContractFixtureLoaderTest.kt`
- Create: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/test/kotlin/com/mavio/network/FormEncodingContractFixtureTest.kt`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/docs/android-network-contract.md`
- Modify: `docs/superpowers/issues/2026-06-30-network-form-encoding-contract-fixtures.md`

- [x] **Step 1: Write the shared fixture**

Create `NetworkContractFixtures/form-encoding.json` with:

```json
{
  "version": 1,
  "cases": [
    {
      "name": "sorted fields and standard form delimiters",
      "fields": [
        { "name": "token", "value": "a+b&c=d" },
        { "name": "name", "value": "Mavio AI" },
        { "name": "locale", "value": "中文" }
      ],
      "expectedIOSBody": "locale=%E4%B8%AD%E6%96%87&name=Mavio+AI&token=a%2Bb%26c%3Dd",
      "expectedAndroidBody": "locale=%E4%B8%AD%E6%96%87&name=Mavio+AI&token=a%2Bb%26c%3Dd"
    },
    {
      "name": "empty values and form special characters",
      "fields": [
        { "name": "empty", "value": "" },
        { "name": "symbols", "value": ":/?#[]@!$&'()*+,;=" },
        { "name": "star*key", "value": "* value" }
      ],
      "expectedIOSBody": "empty=&star*key=*+value&symbols=%3A%2F%3F%23%5B%5D%40%21%24%26%27%28%29*%2B%2C%3B%3D",
      "expectedAndroidBody": "empty=&star*key=*+value&symbols=%3A%2F%3F%23%5B%5D%40%21%24%26%27%28%29*%2B%2C%3B%3D"
    }
  ]
}
```

- [x] **Step 2: Write iOS RED fixture loader test**

In `Packages/MavioNetwork/Tests/MavioNetworkTests/ContractFixtureLoader.swift`, add the enum case:

```swift
case formEncoding = "form-encoding.json"
```

Run:

```bash
swift test --package-path Packages/MavioNetwork --filter ContractFixtureLoaderTests
```

Expected: PASS after the fixture exists. If run before Step 1, it fails because `form-encoding.json` is missing.

- [x] **Step 3: Write iOS RED form contract test**

Create `Packages/MavioNetwork/Tests/MavioNetworkTests/FormEncodingContractFixtureTests.swift` with a test that:

```swift
let fixture = try ContractFixtureLoader.load(ContractFixtureName.formEncoding, as: FormEncodingFixtureCase.self)
let endpoint = Endpoint<EmptyResponse>(
    destination: .mavio(path: try MavioPath.dynamic("/fixture/form"), auth: .none),
    method: .post,
    task: .body(.form(Dictionary(uniqueKeysWithValues: testCase.fields.map { ($0.name, $0.value) }))),
    responseDecoder: .empty
)
let request = try await makeClient().prepare(endpoint).urlRequest
XCTAssertEqual(String(data: try XCTUnwrap(request.httpBody), encoding: .utf8), testCase.expectedIOSBody)
XCTAssertEqual(testCase.expectedIOSBody, testCase.expectedAndroidBody)
XCTAssertNil(testCase.platformDifferenceReason)
```

Run:

```bash
swift test --package-path Packages/MavioNetwork --filter FormEncodingContractFixtureTests
```

Expected: PASS after the fixture and test are present, proving current iOS runtime behavior matches the shared contract.

- [x] **Step 4: Write Android RED fixture loader coverage**

In `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/test/kotlin/com/mavio/network/ContractFixtureLoaderTest.kt`, add:

```kotlin
"form-encoding.json" to 2
```

to the `minimumCaseCounts` map and add `"form-encoding.json"` to `createFixtureRoot(...)`.

Run:

```bash
cd /Users/leoqin/Developer/Mavio/mavio_android
JAVA_HOME=/opt/homebrew/opt/openjdk@17/libexec/openjdk.jdk/Contents/Home PATH="$JAVA_HOME/bin:$PATH" ./gradlew :mavio-network:test --tests '*ContractFixtureLoaderTest'
```

Expected: PASS after the fixture exists and temp fixture helper includes the new file.

- [x] **Step 5: Write Android form contract test**

Create `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/test/kotlin/com/mavio/network/FormEncodingContractFixtureTest.kt` with a test that:

```kotlin
val request = preparer.prepare(
    Endpoint(
        destination = NetworkDestination.Mavio(
            path = MavioPath.dynamic("/fixture/form"),
            auth = MavioAuthPolicy.None
        ),
        method = HttpMethod.Post,
        task = NetworkTask.Body(RequestBody.Form(fields(testCase))),
        responseDecoder = ResponseDecoder.empty()
    )
)
assertEquals(testCase.string("expectedAndroidBody"), request.bodyBytes?.decodeToString(), testCase.string("name"))
assertEquals(testCase.string("expectedIOSBody"), testCase.string("expectedAndroidBody"), testCase.string("name"))
assertEquals(null, testCase.optionalString("platformDifferenceReason"), testCase.string("name"))
```

Run:

```bash
cd /Users/leoqin/Developer/Mavio/mavio_android
JAVA_HOME=/opt/homebrew/opt/openjdk@17/libexec/openjdk.jdk/Contents/Home PATH="$JAVA_HOME/bin:$PATH" ./gradlew :mavio-network:test --tests '*FormEncodingContractFixtureTest'
```

Expected: PASS, proving current Android runtime behavior matches the shared contract.

- [x] **Step 6: Document the contract distinction**

In `/Users/leoqin/Developer/Mavio/mavio_android/docs/android-network-contract.md`, add one bullet under `Intentional Matches`:

```markdown
- `application/x-www-form-urlencoded` request bodies match iOS byte-for-byte using HTML form semantics: field names are sorted deterministically, spaces encode as `+`, literal plus signs encode as `%2B`, `*` remains unescaped, and other non-form-safe bytes use uppercase UTF-8 percent encoding. This is intentionally distinct from endpoint query encoding, which uses RFC 3986 unreserved-only percent encoding and emits spaces as `%20`.
```

- [x] **Step 7: Run focused verification**

Run:

```bash
swift test --package-path Packages/MavioNetwork --filter FormEncodingContractFixtureTests
swift test --package-path Packages/MavioNetwork --filter ContractFixtureLoaderTests
cd /Users/leoqin/Developer/Mavio/mavio_android
JAVA_HOME=/opt/homebrew/opt/openjdk@17/libexec/openjdk.jdk/Contents/Home PATH="$JAVA_HOME/bin:$PATH" ./gradlew :mavio-network:test --tests '*FormEncodingContractFixtureTest' --tests '*ContractFixtureLoaderTest'
```

Expected: all commands pass.

- [x] **Step 8: Close the issue and commit**

Update `docs/superpowers/issues/2026-06-30-network-form-encoding-contract-fixtures.md`:

```markdown
Status: complete
Label: ready-for-agent
```

Check all acceptance criteria, add verification commands under `## Verification`, and add completion notes stating that no production encoding code changed.

Commit iOS root documentation/fixture/test changes and Android nested test/doc changes separately if the git repositories require separate commits.
