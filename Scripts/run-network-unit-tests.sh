#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)"
IOS_REPO="$(cd "$SCRIPT_DIR/.." && pwd -P)"
ANDROID_REPO="${MAVIO_ANDROID_REPO:-/Users/leoqin/Developer/Mavio/mavio_android}"
TEST_TIMEOUT_SECONDS="${MAVIO_TEST_TIMEOUT_SECONDS:-1800}"
DISCOVERY_TIMEOUT_SECONDS="${MAVIO_IOS_SIM_DISCOVERY_TIMEOUT_SECONDS:-45}"
TERMINATION_GRACE_SECONDS="${MAVIO_TEST_TERMINATION_GRACE_SECONDS:-15}"
LOG_DIR="${MAVIO_TEST_LOG_DIR:-$IOS_REPO/.network-test-logs/unit/$(date +%Y%m%d-%H%M%S)-$$}"

phase_names=()
phase_statuses=()
phase_logs=()

mkdir -p "$LOG_DIR"

validate_positive_integer() {
  local name="$1"
  local value="$2"

  if [[ ! "$value" =~ ^[1-9][0-9]*$ ]]; then
    printf "error: %s must be a positive integer, got '%s'\n" "$name" "$value" >&2
    return 1
  fi
}

validate_positive_integer "MAVIO_TEST_TIMEOUT_SECONDS" "$TEST_TIMEOUT_SECONDS"
validate_positive_integer "MAVIO_IOS_SIM_DISCOVERY_TIMEOUT_SECONDS" "$DISCOVERY_TIMEOUT_SECONDS"
validate_positive_integer "MAVIO_TEST_TERMINATION_GRACE_SECONDS" "$TERMINATION_GRACE_SECONDS"

strict_network_evidence_enabled() {
  [[ "${MAVIO_NETWORK_STRICT_EVIDENCE:-}" == "1" ]]
}

enforce_strict_network_evidence_preflight() {
  if ! strict_network_evidence_enabled; then
    return 0
  fi

  if [[ "${MAVIO_SKIP_IOS:-}" == "1" ]]; then
    printf "error: refusing to pass with MAVIO_NETWORK_STRICT_EVIDENCE=1 and MAVIO_SKIP_IOS=1.\n" >&2
    return 1
  fi

  if [[ "${MAVIO_SKIP_ANDROID:-}" == "1" ]]; then
    printf "error: refusing to pass with MAVIO_NETWORK_STRICT_EVIDENCE=1 and MAVIO_SKIP_ANDROID=1.\n" >&2
    return 1
  fi
}

quote_command() {
  local quoted=()
  local arg

  for arg in "$@"; do
    printf -v arg "%q" "$arg"
    quoted+=("$arg")
  done

  printf "%s" "${quoted[*]}"
}

validate_android_gradle_wrapper() {
  if [[ ! -x "$ANDROID_REPO/Scripts/validate-gradle-wrapper.sh" ]]; then
    printf "error: missing Android Gradle wrapper validator at %s/Scripts/validate-gradle-wrapper.sh. Set MAVIO_ANDROID_REPO.\n" "$ANDROID_REPO" >&2
    return 1
  fi

  (cd "$ANDROID_REPO" && bash Scripts/validate-gradle-wrapper.sh)
}

run_android_gradle() {
  local private_root private_home private_gradle_home wrapper_name status errexit_was_set=0
  private_root="$(mktemp -d)"
  private_home="$private_root/home"
  private_gradle_home="$private_root/gradle-user-home"
  mkdir -p "$private_home" "$private_gradle_home" || {
    rm -rf "$private_root"
    return 1
  }
  wrapper_name="gradle""w"
  case "$-" in
    *e*) errexit_was_set=1; set +e ;;
  esac
  (
    trap 'rm -rf "$private_root"' EXIT INT TERM
    env \
      -u GRADLE_OPTS \
      -u JAVA_TOOL_OPTIONS \
      -u JDK_JAVA_OPTIONS \
      -u _JAVA_OPTIONS \
      HOME="$private_home" \
      GRADLE_USER_HOME="$private_gradle_home" \
      "$PWD/$wrapper_name" "$@"
  )
  status="$?"
  rm -rf "$private_root"
  if [[ "$errexit_was_set" -eq 1 ]]; then
    set -e
  fi
  return "$status"
}

terminate_timed_out_process() {
  local pid="$1"

  kill -TERM -- "-$pid" 2>/dev/null || true
  kill -TERM "$pid" 2>/dev/null || true
  sleep "$TERMINATION_GRACE_SECONDS"
  kill -KILL -- "-$pid" 2>/dev/null || true
  kill -KILL "$pid" 2>/dev/null || true
  wait "$pid" 2>/dev/null || true
}

run_with_timeout() {
  local timeout_seconds="$1"
  shift

  local pid start now status

  /usr/bin/perl -e 'setpgrp(0, 0) or die "setpgrp: $!\n"; exec @ARGV or die "exec @ARGV: $!\n";' "$@" &
  pid="$!"
  start="$(date +%s)"

  while kill -0 "$pid" 2>/dev/null; do
    now="$(date +%s)"
    if (( now - start >= timeout_seconds )); then
      printf "Command timed out after %ss: %s\n" "$timeout_seconds" "$(quote_command "$@")" >&2
      terminate_timed_out_process "$pid"
      return 124
    fi

    sleep 1
  done

  set +e
  wait "$pid"
  status="$?"
  set -e

  return "$status"
}

phase_log_name() {
  printf "%s" "$1" | tr -cs '[:alnum:]_.-' '_'
}

record_phase() {
  phase_names+=("$1")
  phase_statuses+=("$2")
  phase_logs+=("$3")
}

run_phase() {
  local name="$1"
  local function_name="$2"
  local log_file status

  log_file="$LOG_DIR/$(phase_log_name "$name").log"

  printf "\n==> %s\n" "$name"
  printf "Log: %s\n" "$log_file"

  set +e
  run_with_timeout "$TEST_TIMEOUT_SECONDS" "$BASH" "$0" __run_phase "$function_name" >"$log_file" 2>&1
  status="$?"
  set -e

  if [[ "$status" -eq 0 ]]; then
    printf "PASS %s\n" "$name"
    record_phase "$name" "PASS" "$log_file"
  else
    printf "FAIL %s (status %s)\n" "$name" "$status" >&2
    printf "Last log lines from %s:\n" "$log_file" >&2
    tail -n 80 "$log_file" >&2 || true
    record_phase "$name" "FAIL" "$log_file"
  fi

  return "$status"
}

skip_phase() {
  local name="$1"
  local reason="$2"
  local log_file

  log_file="$LOG_DIR/$(phase_log_name "$name").log"
  {
    printf "SKIP %s\n" "$name"
    printf "%s\n" "$reason"
  } >"$log_file"

  printf "\n==> %s\n" "$name"
  printf "SKIP %s (%s)\n" "$name" "$reason"
  printf "Log: %s\n" "$log_file"
  record_phase "$name" "SKIP" "$log_file"
}

print_summary() {
  local failed=0
  local index

  printf "\n== Network unit test summary ==\n"
  printf "iOS repo: %s\n" "$IOS_REPO"
  printf "Android repo: %s\n" "$ANDROID_REPO"
  printf "Logs: %s\n" "$LOG_DIR"

  for index in "${!phase_names[@]}"; do
    printf "%-32s %-5s %s\n" "${phase_names[$index]}" "${phase_statuses[$index]}" "${phase_logs[$index]}"
    if [[ "${phase_statuses[$index]}" == "FAIL" ]]; then
      failed=1
    fi
  done

  return "$failed"
}

find_ios_simulator_id() {
  local devices_json devices_file status

  devices_json="$(run_with_timeout "$DISCOVERY_TIMEOUT_SECONDS" xcrun simctl list -j devices available)" || return "$?"
  devices_file="$(mktemp)"
  printf "%s" "$devices_json" >"$devices_file"

  set +e
  run_with_timeout "$DISCOVERY_TIMEOUT_SECONDS" ruby -rjson -e '
    devices = JSON.parse(File.read(ARGV.fetch(0))).fetch("devices", {})
    iphones = devices.values.flatten.select do |device|
      device["isAvailable"] != false && device["name"].to_s.include?("iPhone")
    end

    preferred = ENV["MAVIO_IOS_TEST_SIMULATOR_NAME"]
    selected =
      (preferred && iphones.find { |device| device["name"] == preferred }) ||
      iphones.find { |device| device["state"] == "Booted" } ||
      iphones.find { |device| device["name"] == "iPhone 16" } ||
      iphones.first

    puts selected["udid"] if selected
  ' "$devices_file"
  status="$?"
  set -e

  rm -f "$devices_file"
  return "$status"
}

ios_destination() {
  if [[ -n "${MAVIO_IOS_TEST_DESTINATION:-}" ]]; then
    printf "%s" "$MAVIO_IOS_TEST_DESTINATION"
    return 0
  fi

  local simulator_id
  simulator_id="$(find_ios_simulator_id)" || return "$?"
  if [[ -z "$simulator_id" ]]; then
    printf "error: no available iPhone simulator found. Set MAVIO_IOS_TEST_DESTINATION.\n" >&2
    return 1
  fi

  printf "id=%s" "$simulator_id"
}

find_jdk17_home() {
  local candidate java_home
  local -a candidates=("$@")
  local explicit_candidates=0

  if [[ "$#" -gt 0 ]]; then
    explicit_candidates=1
  else
    [[ -n "${JAVA_HOME:-}" ]] && candidates+=("$JAVA_HOME")
    java_home="$(/usr/libexec/java_home -v 17 2>/dev/null || true)"
    [[ -n "$java_home" ]] && candidates+=("$java_home")
    candidates+=("/opt/homebrew/opt/openjdk@17" "/usr/local/opt/openjdk@17")
    if command -v brew >/dev/null 2>&1; then
      java_home="$(brew --prefix openjdk@17 2>/dev/null || true)"
      [[ -n "$java_home" ]] && candidates+=("$java_home")
    fi
  fi

  for candidate in "${candidates[@]}"; do
    if jdk_home_is_exact_17 "$candidate"; then
      printf "%s" "$candidate"
      return 0
    fi
  done

  if [[ "$explicit_candidates" -eq 0 ]]; then
    java_home_from_path
    return "$?"
  fi
  return 1
}

jdk_home_is_exact_17() {
  local candidate="$1"
  local java_version

  [[ -n "$candidate" && -x "$candidate/bin/java" ]] || return 1
  java_version="$("$candidate/bin/java" -version 2>&1 | awk -F '"' '/version/ { print $2; exit }')" || true
  [[ "$(java_major_version "$java_version")" == "17" ]]
}

java_home_from_path() {
  local java_bin java_home java_version

  java_bin="$(command -v java 2>/dev/null || true)"
  [[ -n "$java_bin" ]] || return 1
  java_version="$("$java_bin" -version 2>&1 | awk -F '"' '/version/ { print $2; exit }')" || true
  [[ "$(java_major_version "$java_version")" == "17" ]] || return 1
  java_home="$("$java_bin" -XshowSettings:properties -version 2>&1 | awk -F '=' '/^[[:space:]]*java.home[[:space:]]*=/ { sub(/^[[:space:]]+/, "", $2); sub(/[[:space:]]+$/, "", $2); print $2; exit }')"
  jdk_home_is_exact_17 "$java_home" || return 1
  printf "%s" "$java_home"
}

java_major_version() {
  local version="$1"

  printf "%s" "$version" | sed -E 's/^1\.([0-9]+).*/\1/; s/^([0-9]+).*/\1/'
}

phase_ios_package_tests() {
  local MAVIO_NETWORK_CONTRACT_FIXTURES="$IOS_REPO/NetworkContractFixtures"
  export MAVIO_NETWORK_CONTRACT_FIXTURES
  local swift_test_log

  cd "$IOS_REPO"
  swift_test_log="$LOG_DIR/ios-package-swift-test-output.log"
  swift test --package-path Packages/MavioNetwork >"$swift_test_log" 2>&1
  cat "$swift_test_log"
  assert_ios_package_swift_tests_executed
}

ios_package_required_swift_test_filters() {
  cat <<'EOF'
	RetryIdempotencyContractFixtureTests/testPipelineMatchesSharedRetryIdempotencyFixtures
	RedirectPolicyContractFixtureTests/testManagedSessionMatchesSharedRedirectPolicyFixtures
	Auth401ReplayContractFixtureTests/testPipelineMatchesSharedAuth401ReplayFixtures
	Auth401ReplayContractFixtureTests/testCorePipelineMissingTokenRemainsInvalidRequestBeforeTransport
	ContractFixtureLoaderTests/testFixtureChecksumManifestMatchesSharedFixtures
	SessionEpochContractFixtureTests/testRequiredRuntimeScenariosMatchSharedSessionEpochContract
	NetworkPipelineTests/testEpochRetirementAfter503PreventsHTTPRetry
	NetworkPipelineTests/testEpochRetirementAfterTransportFailurePreventsRetry
	NetworkPipelineTests/testEpochCrossAccount401DoesNotClearReplacementSession
	NetworkPipelineTests/testEpochProactiveRefreshFailureDoesNotSendRetiredFallback
	NetworkPipelineTests/testEpochSameEpochRefreshUpdatesGenerationAndAllowsReplay
	NetworkPipelineTests/testEpochRetirementDuringRetrySleepPreventsNextAttempt
	NetworkPipelineTests/testEpochRetirementDuringNonCooperativeDecodeDiscardsResult
	NetworkPipelineTests/testEpochStaleTerminalFailureGateDoesNotClearReplacementSession
	NetworkPipelineTests/testEpochRetirementFromTerminalProgressObserverDoesNotDiscardCommittedResult
	NetworkRequestEpochLeaseTests/testSendSuccessAcquiresAndFinishesLease
	NetworkRequestEpochLeaseTests/testPreCancelledSendDoesNotAdmitEpochOperationAuthOrTransport
	NetworkRequestEpochLeaseTests/testPreCancelledClosedClientSendThrowsCancellationBeforeAdmission
	NetworkRequestEpochLeaseTests/testPreCancelledClosedClientRefreshThrowsCancellationBeforeAdmission
	NetworkRequestEpochLeaseTests/testPreCancelledClosedClientRetiredSessionSignOutConsumesAuthorizationBeforeCancellation
	NetworkRequestEpochLeaseTests/testPreCancelledClosedClientTokenlessRetiredSessionSignOutReturnsBeforeCancellationAndCloseChecks
	NetworkRequestEpochLeaseTests/testRetiredSessionSignOutCancellationBeforeCheckpointWinsOverResolvedTransportOutcome
	NetworkRequestEpochLeaseTests/testRetiredSessionSignOutCancellationAfterCheckpointPreservesResolvedTransportOutcome
	NetworkRequestEpochLeaseTests/testRefreshSuccessFinishesLease
	NetworkRequestEpochLeaseTests/testRefreshSuccessCommittedBeforeFinishTimeRetirementIsDelivered
	NetworkRequestEpochLeaseTests/testRefreshFailureFinishesLease
	NetworkRequestEpochLeaseTests/testRefreshCallerCancellationFinishesLease
	NetworkRequestEpochLeaseTests/testCallerCancellationWinsOverConsumablePublishedFailureAfterLeaseSelfRetirement
	NetworkRequestEpochLeaseTests/testEscapedChildBorrowKeepsLeaseFencedUntilChildFinishes
	NetworkRequestEpochLeaseTests/testInheritedCommittedOrdinaryFailureSurvivesRetirementBeforeRequestEpochCleanup
	ManagedSessionCollectorPublicationTests/testCollectorDeliversFirstTerminalResultThatArrivesBeforeContinuationPublication
	ManagedSessionCollectorPublicationTests/testCallerCancellationAfterPublicationPreventsTaskStart
	EndpointAuthPolicyTests/testRefreshableEndpointProactiveRefreshFailureUsesCurrentTokenAndDoesNotNotify
	CoordinatedAuthSessionTests/testCoordinatedAuthSessionRefreshFailureNotifiesOnce
	CoordinatedAuthSessionTests/testClosedSessionRejectsForeignSameIDCommitAuthorization
	TokenRefreshCoordinatorTests/testSameRefreshFlightCanReportFailureOnlyOnce
	TokenRefreshCoordinatorTests/testCaughtSameScopeCommitReentryFailsFastAndOuterCommitSucceedsOnce
	TokenRefreshCoordinatorTests/testClosingIdleScopeRejectsLaterRefreshWithoutLoadOrCommit
	TokenRefreshCoordinatorTests/testClosingScopeOnOneCoordinatorDoesNotCloseSameScopeOnAnotherCoordinator
	NetworkPipelineTests/testUploadTimeoutProfileRoutesNonStandardUploadDataThroughDedicatedURLSession
	NetworkPipelineTests/testUploadSessionInheritsParentConfigurationAndAppliesUploadTimeouts
	NetworkPipelineTests/testUploadTimeoutProfileDedicatedSessionInvalidatesOnSuccessFailureAndCancellation
	NetworkPipelineTests/testUploadFileWithDefaultOptionsRejectsInvalidFilesBeforeProgressOrSend
	NetworkPipelineTests/testURLSessionUploadFileWithMissingFileThrowsFileNotFoundWithoutProgress
	NetworkPipelineTests/testEndpointFailureClassifierMapsRefreshableUnauthorizedAndTerminalFailures
	NetworkPipelineTests/testAcceptedRetryableStatusUsesEndpointBodyLimit
	NetworkPipelineTests/testAcceptedRetryableStatusJSONUsesEndpointBodyLimit
NetworkPipelineTests/testHTTPStatusRetryRetriesGet429UsingRetryAfterDelta
NetworkPipelineTests/testCancellationDoesNotRetryHTTPStatusRetryAfterSleep
NetworkPipelineTests/testNetworkClientCloseCancelsInFlightOwnedURLSessionRequest
NetworkPipelineTests/testDefaultManagedSessionRejectsCrossOriginRedirect
NetworkPipelineTests/testRequestLoggingRedactsAuthorizationHeader
NetworkPipelineTests/testQueuedUploadProgressReleasesHandlerAfterCancellation
EOF
}

assert_ios_package_swift_tests_executed() {
  local filter safe_filter log_file list_file

  list_file="$LOG_DIR/ios-package-required-list.log"
  swift test --package-path Packages/MavioNetwork list >"$list_file" 2>&1 || return "$?"
  cat "$list_file"
  while IFS= read -r filter; do
    filter="$(printf "%s" "$filter" | sed -E 's/^[[:space:]]+//; s/[[:space:]]+$//')"
    [[ -n "$filter" ]] || continue
    safe_filter="$(printf "%s" "$filter" | tr -cs '[:alnum:]_.-' '_')"
    log_file="$LOG_DIR/ios-package-required-${safe_filter}.log"
    local exact_identifier anchored_filter
    exact_identifier="MavioNetworkTests.$filter"
    ruby - "$list_file" "$exact_identifier" <<'RUBY'
      list_file, exact_identifier = ARGV
      listed_tests = File.readlines(list_file, encoding: "UTF-8", chomp: true)
      unless listed_tests.include?(exact_identifier)
        warn "error: iOS package SwiftPM required test is not listed exactly: #{exact_identifier}"
        exit 1
      end
RUBY
    local list_guard_status="$?"
    if [[ "$list_guard_status" -ne 0 ]]; then
      return "$list_guard_status"
    fi
    anchored_filter="$(ruby -e 'print "^" + Regexp.escape(ARGV.fetch(0)) + "$"' "$exact_identifier")"
    swift test --package-path Packages/MavioNetwork --filter "$anchored_filter" >"$log_file" 2>&1 || return "$?"
    cat "$log_file"
    ruby - "$log_file" "$filter" <<'RUBY'
      log_file, filter = ARGV
      suite, test_name = filter.split("/", 2)
      unless suite && test_name
        warn "error: invalid required SwiftPM test filter #{filter.inspect}"
        exit 2
      end

      text = File.read(log_file, encoding: "UTF-8")
      if text.include?("Executed 0 tests") || !text.match?(/Executed 1 test, with 0 failures/)
        warn "error: iOS package SwiftPM required test did not pass: #{filter}"
        exit 1
      end
RUBY
    local guard_status="$?"
    if [[ "$guard_status" -ne 0 ]]; then
      return "$guard_status"
    fi
  done < <(ios_package_required_swift_test_filters)
}

phase_ios_backend_smoke_tool_tests() {
  cd "$IOS_REPO/Tools/MavioBackendSmoke"
  swift test
}

assert_ios_app_xctest_executed() {
  local result_bundle="$1"

  xcrun xcresulttool get test-results tests --path "$result_bundle" --compact |
    ruby -rjson -e '
      required_suites = {
        "NetworkWiringTests" => false,
        "RealBackendConfigurationTests" => false
      }
      required_tests = {
        "NetworkWiringTests" => {
          "testDefaultAPIClientDependenciesLetCoordinatorOwnLoginReset()" => false,
          "testDefaultAPIClientSessionInvalidationDrivesLoginRequiredState()" => false,
          "testFactoryProducedRefreshClientTerminalFailureMarksLoginRequiredAndCancelsRetiredCaller()" => false,
          "testBeginTransitionRetiresLeaseAndClosesAdmission()" => false,
          "testTransitionLinearizesBeforeConcurrentLeaseFinish()" => false,
          "testTransitionLinearizesBeforeOutcomeCommitWhileLeaseRemainsBorrowed()" => false,
          "testOutcomeCommitLinearizesBeforeLaterTransitionWhileLeaseRemainsBorrowed()" => false,
          "testLosingLeaseFinishPublishesRetirementBeforeTransitionCancellationLoop()" => false,
          "testLeaseFinishLinearizesBeforeLaterTransition()" => false,
          "testSignOutRetirementPreventsSameSessionRefreshFromRestoringAToken()" => false,
          "testAppAPIClientSignOutSendsRetiredATokenAndPreservesNewerBLogin()" => false,
          "testRetiredRefreshScopeCommitCannotOverwriteNewLogin()" => false,
          "testRetiredRefreshScopeDiscardCannotRemoveCurrentEpochRefresh()" => false,
          "testRetiredRefreshScopeFailureCleanupCannotInvalidateNewLogin()" => false,
          "testCloseRetiresLeasesAndPermanentlyClosesAdmission()" => false,
          "testClosePreventsInFlightTransitionFromReopeningAdmission()" => false,
          "testAppAuthSessionCoordinatorDoesNotReturnStaleTokenWhenLoginRequired()" => false,
          "testUserCoreTerminalSessionClearRequiresLoginUntilNewTokenStored()" => false,
          "testUserCoreLoginRequiredResetRejectsStaleRefreshCommitGeneration()" => false,
          "testAppAPIClientCommitAuthSessionRequiresCurrentSessionGeneration()" => false,
          "testAppAPIClientCommitAuthSessionRejectsStaleLoginAfterLoginRequired()" => false,
          "testAppAPIClientCommitAuthSessionRejectsStaleLoginAfterNewerLogin()" => false,
          "testAppAdapterRejectsRetiredSameIDAuthorizationForReplacementSession()" => false,
          "testAppAuthSessionCoordinatorCurrentTokenContextCloseRaceDoesNotReturnToken()" => false,
          "testAppAuthSessionCoordinatorRefreshableCurrentTokenRaceDoesNotReturnStaleTokenWhenLoginRequired()" => false,
          "testAppAuthSessionCoordinatorRefreshableCurrentTokenRaceRefreshesExpiredReplacementToken()" => false,
          "testSetLoginVCEmitsLoginRequiredNotification()" => false,
          "testUserCoreLoginRequiredStateIsDurableAndClearedByTokenUpdate()" => false,
          "testAppSessionViewStateMarksLoginRequiredWhenNotificationArrives()" => false,
          "testAppSessionViewStateReadsDurableLoginRequiredStateForLateObservers()" => false,
          "testAppSessionViewStateDoesNotShowNetworkWiringBeforeDurableLoginStateLoads()" => false,
          "testAppSessionViewStateClearsLoginRequiredWhenTokenIsStored()" => false,
          "testAppSessionViewStateRemovesObserverFromInjectedNotificationCenter()" => false,
          "testContentViewBindsLoginRequiredStateToRenderedBranchContent()" => false,
          "testContentViewBodyUsesSessionStateToSelectRenderedBranch()" => false,
          "testContentViewBranchMappingUsesSessionDisplayState()" => false,
          "testFactoryProducedRefreshClientFailureDoesNotClearNewerLoginGeneration()" => false,
          "testAppAuthSessionCoordinatorTerminalFailurePublishesLoginRequiredAndReplacementLoginClearsIt()" => false,
          "testAppAuthSessionCoordinatorRequiresLoginWhenProtectedCurrentTokenIsMissing()" => false,
          "testAppAuthSessionCoordinatorMissingProtectedTokenReportsLoginRequiredOnce()" => false,
          "testAppAuthSessionCoordinatorMissingProtectedTokenDoesNotClearNewerLogin()" => false,
          "testAppAuthSessionCoordinatorCancellationBeforeMissingProtectedTokenReportDoesNotRequireLogin()" => false,
          "testMissingProtectedTokenNewerLoginNoOpDoesNotPublishAuthoritativeFailure()" => false,
          "testMissingProtectedTokenPublicationWaitsForOverlappingClearAggregate()" => false,
          "testAppAuthSessionCoordinatorCancellationInMissingTokenAdmissionSnapshotWindowDoesNotRequireLogin()" => false,
          "testAppAuthSessionCoordinatorCancellationAfterMissingProtectedTokenCleanupAdmissionRequiresLogin()" => false,
          "testAppAuthSessionCoordinatorRepeatedTerminalRefreshFailureKeepsLoginRequiredGenerationStable()" => false,
          "testAppAuthSessionCoordinatorUsesStateOnlySessionInvalidationContract()" => false,
          "testAppAuthSessionCoordinatorOverlappingRefreshFailureClearHonorsLaterBoundGeneration()" => false,
          "testAppAuthSessionCoordinatorOverlappingPublicRefreshFailureClearsCurrentGeneration()" => false,
          "testAppAuthSessionCoordinatorOverlappingPublicRefreshFailureDoesNotLoseInvalidationDuringGenerationCapture()" => false,
          "testAppAuthSessionCoordinatorCloseThenRefreshFailurePreservesCurrentSessionState()" => false,
          "testCloseBeforeSessionRetirementWriteBoundaryPreservesReplacementSession()" => false,
          "testCancelledBeginAuthSessionCommitRevokesPendingAuthorizationAfterRetirement()" => false,
          "testPrecancelledAuthSessionCommitRejectsStoreAdmission()" => false,
          "testAuthSessionCommitCancellationBeforeStoreAdmissionRevokesPendingCommit()" => false,
          "testAuthSessionCommitCancellationAfterStoreAdmissionCompletesExactlyOnce()" => false,
          "testCloseBeforeAuthSessionCommitWriteBoundaryRevokesPendingCommit()" => false,
          "testCloseAfterAuthSessionCommitWriteBoundaryPreservesSuccessfulResult()" => false,
          "testAppAuthSessionCoordinatorCloseMakesRefreshFailureHandlingNoOp()" => false,
          "testAppAuthSessionCoordinatorOverlappingRefreshFailuresForSameClearPublishLoginRequiredState()" => false,
          "testAppAuthSessionCoordinatorRefreshFailureThatPreservesNewerTokenKeepsLoginNotRequired()" => false
        },
        "RealBackendConfigurationTests" => {
          "testLoadRequiresExplicitVerificationCodeByDefault()" => false,
          "testLoadRequiresExplicitBaseURLInReleaseGateMode()" => false
        }
      }

      walk = lambda do |node, current_suite|
        next_suite = current_suite
        if node["nodeType"] == "Test Suite" && required_suites.key?(node["name"])
          result = node["result"].to_s
          abort "error: iOS app XCTest suite #{node["name"]} did not pass: #{result}" unless result == "Passed"
          required_suites[node["name"]] = true
          next_suite = node["name"]
        elsif node["nodeType"] == "Test Case" &&
            current_suite &&
            required_tests.fetch(current_suite, {}).key?(node["name"])
          result = node["result"].to_s
          abort "error: iOS app XCTest case #{current_suite}.#{node["name"]} did not pass: #{result}" unless result == "Passed"
          required_tests.fetch(current_suite)[node["name"]] = true
        end
        Array(node["children"]).each { |child| walk.call(child, next_suite) }
      end

      Array(JSON.parse(STDIN.read)["testNodes"]).each { |node| walk.call(node, nil) }
      missing = required_suites.select { |_name, seen| !seen }.keys +
        required_tests.flat_map { |suite, tests| tests.select { |_name, seen| !seen }.keys.map { |test| "#{suite}.#{test}" } }
      abort "error: iOS app XCTest result bundle did not include required suite(s): #{missing.join(", ")}" unless missing.empty?
    '
}

phase_ios_app_network_wiring_tests() {
  local destination xcodebuild_log xcodebuild_status result_bundle

  cd "$IOS_REPO"
  destination="$(ios_destination)"
  printf "Destination: %s\n" "$destination"
  xcodebuild_log="$(mktemp)"
  result_bundle="$(mktemp -d)/NetworkUnitAppXCTest.xcresult"
  set +e
  xcodebuild test \
    -project Mavio.xcodeproj \
    -scheme Mavio \
    -destination "$destination" \
    -only-testing:MavioTests/NetworkWiringTests \
    -only-testing:MavioTests/RealBackendConfigurationTests \
    -parallel-testing-enabled NO \
    -resultBundlePath "$result_bundle" \
    CODE_SIGNING_ALLOWED=NO 2>&1 | tee "$xcodebuild_log"
  xcodebuild_status="${PIPESTATUS[0]}"
  set -e

  if [[ "$xcodebuild_status" -ne 0 ]]; then
    rm -f "$xcodebuild_log"
    rm -rf "$(dirname "$result_bundle")"
    return "$xcodebuild_status"
  fi

  if ! assert_ios_app_xctest_executed "$result_bundle"; then
    rm -f "$xcodebuild_log"
    rm -rf "$(dirname "$result_bundle")"
    return 1
  fi

  rm -f "$xcodebuild_log"
  rm -rf "$(dirname "$result_bundle")"
}

phase_android_jvm_network_tests() {
  local java_home

  if [[ ! -x "$ANDROID_REPO/gradlew" ]]; then
    printf "error: missing Android Gradle wrapper at %s/gradlew. Set MAVIO_ANDROID_REPO.\n" "$ANDROID_REPO" >&2
    return 1
  fi

  if java_home="$(find_jdk17_home)"; then
    export JAVA_HOME="$java_home"
  else
    printf "error: missing JDK 17. Install JDK 17 or export an exact Java 17 JAVA_HOME before running Android Gradle tests.\n" >&2
    return 1
  fi

  cd "$ANDROID_REPO"
  validate_android_gradle_wrapper
  MAVIO_NETWORK_CONTRACT_FIXTURES="$IOS_REPO/NetworkContractFixtures" \
    MAVIO_REQUIRE_EXTERNAL_CONTRACT_FIXTURES=1 \
    run_android_gradle \
      --no-daemon \
      --dependency-verification strict \
      -Dmavio.networkContractFixtures="$IOS_REPO/NetworkContractFixtures" \
      -Dmavio.requireExternalContractFixtures=true \
      :mavio-network:check :mavio-app-networking:check
}

run_main() {
  local status=0

  printf "Network unit gate\n"
  printf "iOS repo: %s\n" "$IOS_REPO"
  printf "Android repo: %s\n" "$ANDROID_REPO"
  printf "Phase timeout: %ss\n" "$TEST_TIMEOUT_SECONDS"
  printf "Logs: %s\n" "$LOG_DIR"

  enforce_strict_network_evidence_preflight

  if [[ "${MAVIO_SKIP_IOS:-}" == "1" && "${MAVIO_SKIP_ANDROID:-}" == "1" ]]; then
    printf "error: refusing to pass with both MAVIO_SKIP_IOS=1 and MAVIO_SKIP_ANDROID=1.\n" >&2
    return 1
  fi

  if [[ "${MAVIO_SKIP_IOS:-}" == "1" ]]; then
    skip_phase "iOS package tests" "MAVIO_SKIP_IOS=1"
    skip_phase "iOS backend smoke tool tests" "MAVIO_SKIP_IOS=1"
    skip_phase "iOS app network wiring tests" "MAVIO_SKIP_IOS=1"
  else
    run_phase "iOS package tests" phase_ios_package_tests || status=1
    run_phase "iOS backend smoke tool tests" phase_ios_backend_smoke_tool_tests || status=1
    run_phase "iOS app network wiring tests" phase_ios_app_network_wiring_tests || status=1
  fi

  if [[ "${MAVIO_SKIP_ANDROID:-}" == "1" ]]; then
    skip_phase "Android JVM network tests" "MAVIO_SKIP_ANDROID=1"
  else
    run_phase "Android JVM network tests" phase_android_jvm_network_tests || status=1
  fi

  print_summary || status=1
  return "$status"
}

if [[ "${1:-}" == "__run_phase" ]]; then
  shift
  "$@"
elif [[ "${1:-}" == "__assert_ios_package_swift_tests_executed" ]]; then
  shift
  assert_ios_package_swift_tests_executed "$@"
elif [[ "${1:-}" == "__ios_package_required_swift_test_filters" ]]; then
  shift
  ios_package_required_swift_test_filters "$@"
elif [[ "${1:-}" == "__find_jdk17_home" ]]; then
  shift
  find_jdk17_home "$@"
elif [[ "${1:-}" == "__java_home_from_path" ]]; then
  shift
  java_home_from_path "$@"
else
  run_main
fi
