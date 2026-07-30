#!/usr/bin/env ruby
# frozen_string_literal: true

Encoding.default_external = Encoding::UTF_8
Encoding.default_internal = Encoding::UTF_8

require "yaml"
require "json"
require "open3"
require "shellwords"
require "tempfile"
require "tmpdir"
require "fileutils"
require "ripper"
require "set"

ROOT = File.expand_path("..", __dir__)
ANDROID_REPO = File.expand_path(ENV.fetch("MAVIO_ANDROID_REPO", "../mavio_android"), ROOT)
ANDROID_CI_REPOSITORY = "LeoQingit/Mavio_Android"
FORBIDDEN_IOS_COVERAGE_ENV_KEYS = %w[
  MAVIO_IOS_PACKAGE_COVERAGE_MIN_PERCENT
  MAVIO_IOS_PACKAGE_CRITICAL_COVERAGE_MIN_PERCENT
  MAVIO_IOS_PACKAGE_CRITICAL_COVERAGE_PATTERNS
  MAVIO_IOS_APP_COVERAGE_TARGET_NAME
  MAVIO_IOS_APP_COVERAGE_MIN_PERCENT
  MAVIO_IOS_APP_CRITICAL_COVERAGE_MIN_PERCENT
  MAVIO_IOS_APP_CRITICAL_COVERAGE_PATTERNS
].freeze
FORBIDDEN_WORKFLOW_STARTUP_ENV_KEYS = %w[
  BASH_ENV
  ENV
  GITHUB_ENV
  GITHUB_PATH
  RUBYOPT
  PYTHONSTARTUP
  NODE_OPTIONS
  PATH
].freeze
ANDROID_NETWORK_DIRTY_PATHS = [
  ".github",
  "Scripts",
  "gradlew",
  "gradlew.bat",
  "gradle.properties",
  "gradle/verification-metadata.xml",
  "gradle/wrapper/gradle-wrapper.jar",
  "gradle/wrapper/gradle-wrapper.properties",
  "build.gradle.kts",
  "settings.gradle.kts",
  "mavio-app-networking/gradle.lockfile",
  "mavio-app-networking/build.gradle.kts",
  "mavio-app-networking/src/main",
  "mavio-app-networking/src/test",
  "mavio-android-test-host",
  "mavio-real-backend-test-support/gradle.lockfile",
  "mavio-real-backend-test-support/build.gradle.kts",
  "mavio-real-backend-test-support/src",
  "mavio-network/build.gradle.kts",
  "mavio-network"
].freeze
ANDROID_GRADLE_TRUST_PATHS = [
  "gradlew",
  "gradlew.bat",
  "gradle/verification-metadata.xml",
  "gradle/wrapper/gradle-wrapper.jar",
  "gradle/wrapper/gradle-wrapper.properties",
  "mavio-app-networking/gradle.lockfile",
  "mavio-real-backend-test-support/gradle.lockfile"
].freeze
IOS_NETWORK_DIRTY_PATHS = [
  ".github",
  ".gitmodules",
  "Mavio.xcodeproj",
  "Mavio/Networking",
  "Mavio/Requests",
  "Mavio/App/AppSessionViewState.swift",
  "Mavio/App/ContentView.swift",
  "Mavio/Domain/UserCore.swift",
  "MavioTests",
  "NetworkContractFixtures",
  "NetworkContractFixtures.sha256",
  "Packages/MavioNetwork",
  "Scripts",
  "Tools/MavioBackendSmoke"
].freeze
IOS_APP_NETWORK_WIRING_REQUIRED_TESTS = [
  "testDefaultAPIClientDependenciesLetCoordinatorOwnLoginReset()",
  "testDefaultAPIClientSessionInvalidationDrivesLoginRequiredState()",
  "testFactoryProducedRefreshClientTerminalFailureMarksLoginRequiredAndCancelsRetiredCaller()",
  "testBeginTransitionRetiresLeaseAndClosesAdmission()",
  "testTransitionLinearizesBeforeConcurrentLeaseFinish()",
  "testTransitionLinearizesBeforeOutcomeCommitWhileLeaseRemainsBorrowed()",
  "testOutcomeCommitLinearizesBeforeLaterTransitionWhileLeaseRemainsBorrowed()",
  "testLosingLeaseFinishPublishesRetirementBeforeTransitionCancellationLoop()",
  "testLeaseFinishLinearizesBeforeLaterTransition()",
  "testSignOutRetirementPreventsSameSessionRefreshFromRestoringAToken()",
  "testAppAPIClientSignOutSendsRetiredATokenAndPreservesNewerBLogin()",
  "testRetiredRefreshScopeCommitCannotOverwriteNewLogin()",
  "testRetiredRefreshScopeDiscardCannotRemoveCurrentEpochRefresh()",
  "testRetiredRefreshScopeFailureCleanupCannotInvalidateNewLogin()",
  "testCloseRetiresLeasesAndPermanentlyClosesAdmission()",
  "testClosePreventsInFlightTransitionFromReopeningAdmission()",
  "testAppAuthSessionCoordinatorDoesNotReturnStaleTokenWhenLoginRequired()",
  "testUserCoreTerminalSessionClearRequiresLoginUntilNewTokenStored()",
  "testUserCoreLoginRequiredResetRejectsStaleRefreshCommitGeneration()",
  "testAppAPIClientCommitAuthSessionRequiresCurrentSessionGeneration()",
  "testAppAPIClientCommitAuthSessionRejectsStaleLoginAfterLoginRequired()",
  "testAppAPIClientCommitAuthSessionRejectsStaleLoginAfterNewerLogin()",
  "testAppAdapterRejectsRetiredSameIDAuthorizationForReplacementSession()",
  "testAppAuthSessionCoordinatorCurrentTokenContextCloseRaceDoesNotReturnToken()",
  "testAppAuthSessionCoordinatorRefreshableCurrentTokenRaceDoesNotReturnStaleTokenWhenLoginRequired()",
  "testAppAuthSessionCoordinatorRefreshableCurrentTokenRaceRefreshesExpiredReplacementToken()",
  "testSetLoginVCEmitsLoginRequiredNotification()",
  "testUserCoreLoginRequiredStateIsDurableAndClearedByTokenUpdate()",
  "testAppSessionViewStateMarksLoginRequiredWhenNotificationArrives()",
  "testAppSessionViewStateReadsDurableLoginRequiredStateForLateObservers()",
  "testAppSessionViewStateDoesNotShowNetworkWiringBeforeDurableLoginStateLoads()",
  "testAppSessionViewStateClearsLoginRequiredWhenTokenIsStored()",
  "testAppSessionViewStateRemovesObserverFromInjectedNotificationCenter()",
  "testContentViewBindsLoginRequiredStateToRenderedBranchContent()",
  "testContentViewBodyUsesSessionStateToSelectRenderedBranch()",
  "testContentViewBranchMappingUsesSessionDisplayState()",
  "testFactoryProducedRefreshClientFailureDoesNotClearNewerLoginGeneration()",
  "testAppAuthSessionCoordinatorTerminalFailurePublishesLoginRequiredAndReplacementLoginClearsIt()",
  "testAppAuthSessionCoordinatorRequiresLoginWhenProtectedCurrentTokenIsMissing()",
  "testAppAuthSessionCoordinatorMissingProtectedTokenReportsLoginRequiredOnce()",
  "testAppAuthSessionCoordinatorMissingProtectedTokenDoesNotClearNewerLogin()",
  "testAppAuthSessionCoordinatorCancellationBeforeMissingProtectedTokenReportDoesNotRequireLogin()",
  "testMissingProtectedTokenNewerLoginNoOpDoesNotPublishAuthoritativeFailure()",
  "testMissingProtectedTokenPublicationWaitsForOverlappingClearAggregate()",
  "testAppAuthSessionCoordinatorCancellationInMissingTokenAdmissionSnapshotWindowDoesNotRequireLogin()",
  "testAppAuthSessionCoordinatorCancellationAfterMissingProtectedTokenCleanupAdmissionRequiresLogin()",
  "testAppAuthSessionCoordinatorRepeatedTerminalRefreshFailureKeepsLoginRequiredGenerationStable()",
  "testAppAuthSessionCoordinatorUsesStateOnlySessionInvalidationContract()",
  "testAppAuthSessionCoordinatorOverlappingRefreshFailureClearHonorsLaterBoundGeneration()",
  "testAppAuthSessionCoordinatorOverlappingPublicRefreshFailureClearsCurrentGeneration()",
  "testAppAuthSessionCoordinatorOverlappingPublicRefreshFailureDoesNotLoseInvalidationDuringGenerationCapture()",
  "testAppAuthSessionCoordinatorCloseThenRefreshFailurePreservesCurrentSessionState()",
  "testCloseBeforeSessionRetirementWriteBoundaryPreservesReplacementSession()",
  "testCancelledBeginAuthSessionCommitRevokesPendingAuthorizationAfterRetirement()",
  "testPrecancelledAuthSessionCommitRejectsStoreAdmission()",
  "testAuthSessionCommitCancellationBeforeStoreAdmissionRevokesPendingCommit()",
  "testAuthSessionCommitCancellationAfterStoreAdmissionCompletesExactlyOnce()",
  "testCloseBeforeAuthSessionCommitWriteBoundaryRevokesPendingCommit()",
  "testCloseAfterAuthSessionCommitWriteBoundaryPreservesSuccessfulResult()",
  "testAppAuthSessionCoordinatorCloseMakesRefreshFailureHandlingNoOp()",
  "testAppAuthSessionCoordinatorOverlappingRefreshFailuresForSameClearPublishLoginRequiredState()",
  "testAppAuthSessionCoordinatorRefreshFailureThatPreservesNewerTokenKeepsLoginNotRequired()"
].freeze
IOS_PACKAGE_REQUIRED_SWIFT_TEST_FILTERS = [
  "RetryIdempotencyContractFixtureTests/testPipelineMatchesSharedRetryIdempotencyFixtures",
  "RedirectPolicyContractFixtureTests/testManagedSessionMatchesSharedRedirectPolicyFixtures",
  "Auth401ReplayContractFixtureTests/testPipelineMatchesSharedAuth401ReplayFixtures",
  "Auth401ReplayContractFixtureTests/testCorePipelineMissingTokenRemainsInvalidRequestBeforeTransport",
  "ContractFixtureLoaderTests/testFixtureChecksumManifestMatchesSharedFixtures",
  "SessionEpochContractFixtureTests/testRequiredRuntimeScenariosMatchSharedSessionEpochContract",
  "NetworkPipelineTests/testEpochRetirementAfter503PreventsHTTPRetry",
  "NetworkPipelineTests/testEpochRetirementAfterTransportFailurePreventsRetry",
  "NetworkPipelineTests/testEpochCrossAccount401DoesNotClearReplacementSession",
  "NetworkPipelineTests/testEpochProactiveRefreshFailureDoesNotSendRetiredFallback",
  "NetworkPipelineTests/testEpochSameEpochRefreshUpdatesGenerationAndAllowsReplay",
  "NetworkPipelineTests/testEpochRetirementDuringRetrySleepPreventsNextAttempt",
  "NetworkPipelineTests/testEpochRetirementDuringNonCooperativeDecodeDiscardsResult",
  "NetworkPipelineTests/testEpochStaleTerminalFailureGateDoesNotClearReplacementSession",
  "NetworkPipelineTests/testEpochRetirementFromTerminalProgressObserverDoesNotDiscardCommittedResult",
  "NetworkRequestEpochLeaseTests/testSendSuccessAcquiresAndFinishesLease",
  "NetworkRequestEpochLeaseTests/testPreCancelledSendDoesNotAdmitEpochOperationAuthOrTransport",
  "NetworkRequestEpochLeaseTests/testPreCancelledClosedClientSendThrowsCancellationBeforeAdmission",
  "NetworkRequestEpochLeaseTests/testPreCancelledClosedClientRefreshThrowsCancellationBeforeAdmission",
  "NetworkRequestEpochLeaseTests/testPreCancelledClosedClientRetiredSessionSignOutConsumesAuthorizationBeforeCancellation",
  "NetworkRequestEpochLeaseTests/testPreCancelledClosedClientTokenlessRetiredSessionSignOutReturnsBeforeCancellationAndCloseChecks",
  "NetworkRequestEpochLeaseTests/testRetiredSessionSignOutCancellationBeforeCheckpointWinsOverResolvedTransportOutcome",
  "NetworkRequestEpochLeaseTests/testRetiredSessionSignOutCancellationAfterCheckpointPreservesResolvedTransportOutcome",
  "NetworkRequestEpochLeaseTests/testRefreshSuccessFinishesLease",
  "NetworkRequestEpochLeaseTests/testRefreshSuccessCommittedBeforeFinishTimeRetirementIsDelivered",
  "NetworkRequestEpochLeaseTests/testRefreshFailureFinishesLease",
  "NetworkRequestEpochLeaseTests/testRefreshCallerCancellationFinishesLease",
  "NetworkRequestEpochLeaseTests/testCallerCancellationWinsOverConsumablePublishedFailureAfterLeaseSelfRetirement",
  "NetworkRequestEpochLeaseTests/testEscapedChildBorrowKeepsLeaseFencedUntilChildFinishes",
  "NetworkRequestEpochLeaseTests/testInheritedCommittedOrdinaryFailureSurvivesRetirementBeforeRequestEpochCleanup",
  "ManagedSessionCollectorPublicationTests/testCollectorDeliversFirstTerminalResultThatArrivesBeforeContinuationPublication",
  "ManagedSessionCollectorPublicationTests/testCallerCancellationAfterPublicationPreventsTaskStart",
  "EndpointAuthPolicyTests/testRefreshableEndpointProactiveRefreshFailureUsesCurrentTokenAndDoesNotNotify",
  "CoordinatedAuthSessionTests/testCoordinatedAuthSessionRefreshFailureNotifiesOnce",
  "CoordinatedAuthSessionTests/testClosedSessionRejectsForeignSameIDCommitAuthorization",
  "TokenRefreshCoordinatorTests/testSameRefreshFlightCanReportFailureOnlyOnce",
  "TokenRefreshCoordinatorTests/testCaughtSameScopeCommitReentryFailsFastAndOuterCommitSucceedsOnce",
  "TokenRefreshCoordinatorTests/testClosingIdleScopeRejectsLaterRefreshWithoutLoadOrCommit",
  "TokenRefreshCoordinatorTests/testClosingScopeOnOneCoordinatorDoesNotCloseSameScopeOnAnotherCoordinator",
  "NetworkPipelineTests/testUploadTimeoutProfileRoutesNonStandardUploadDataThroughDedicatedURLSession",
  "NetworkPipelineTests/testUploadSessionInheritsParentConfigurationAndAppliesUploadTimeouts",
  "NetworkPipelineTests/testUploadTimeoutProfileDedicatedSessionInvalidatesOnSuccessFailureAndCancellation",
  "NetworkPipelineTests/testUploadFileWithDefaultOptionsRejectsInvalidFilesBeforeProgressOrSend",
  "NetworkPipelineTests/testURLSessionUploadFileWithMissingFileThrowsFileNotFoundWithoutProgress",
  "NetworkPipelineTests/testEndpointFailureClassifierMapsRefreshableUnauthorizedAndTerminalFailures",
  "NetworkPipelineTests/testAcceptedRetryableStatusUsesEndpointBodyLimit",
  "NetworkPipelineTests/testAcceptedRetryableStatusJSONUsesEndpointBodyLimit",
  "NetworkPipelineTests/testHTTPStatusRetryRetriesGet429UsingRetryAfterDelta",
  "NetworkPipelineTests/testCancellationDoesNotRetryHTTPStatusRetryAfterSleep",
  "NetworkPipelineTests/testNetworkClientCloseCancelsInFlightOwnedURLSessionRequest",
  "NetworkPipelineTests/testDefaultManagedSessionRejectsCrossOriginRedirect",
  "NetworkPipelineTests/testRequestLoggingRedactsAuthorizationHeader",
  "NetworkPipelineTests/testQueuedUploadProgressReleasesHandlerAfterCancellation"
].freeze
G2A_BASH = "/bin/bash"
G2A_SYSTEM_PATH = "/usr/bin:/bin:/usr/sbin:/sbin"
G2A_DISPATCH_MARKER = 'if [[ "${1:-}" == "__run_phase" ]]; then'
G2A_PROFILES = [
  { name: "clean local", env: {} },
  { name: "GitHub Actions CI", env: { "CI" => "true", "GITHUB_ACTIONS" => "true" } }
].freeze
IOS_APP_REAL_BACKEND_CONFIGURATION_REQUIRED_TESTS = [
  "testLoadRequiresExplicitVerificationCodeByDefault()",
  "testLoadRequiresExplicitBaseURLInReleaseGateMode()"
].freeze
ANDROID_REF_PIN_RUN_COMMAND = <<~'SH'.freeze
  android_ref_file="mavio_ios/.github/network-ci/android-ref.txt"
  if [ ! -s "$android_ref_file" ]; then
    echo "::error title=Missing Android CI pin::.github/network-ci/android-ref.txt must contain a pinned Android commit SHA."
    exit 1
  fi
  ref_bytes="$(wc -c < "$android_ref_file" | tr -d '[:space:]')"
  android_ref="$(cat "$android_ref_file")"
  if [ "$ref_bytes" != "40" ] && [ "$ref_bytes" != "41" ]; then
    echo "::error title=Invalid Android CI pin::.github/network-ci/android-ref.txt must contain a full 40-character commit SHA."
    exit 1
  fi
  if [ "${#android_ref}" -ne 40 ] || [ -z "${android_ref##*[!0-9a-fA-F]*}" ]; then
    echo "::error title=Invalid Android CI pin::.github/network-ci/android-ref.txt must contain a full 40-character commit SHA."
    exit 1
  fi
  echo "android_ref=$android_ref" >> "$GITHUB_OUTPUT"
SH

def workflow(path)
  YAML.load_file(File.join(ROOT, path))
end

def fetch_path(object, *keys)
  keys.reduce(object) do |current, key|
    current.fetch(key)
  end
end

class G2AValidationFailure < StandardError
  attr_reader :stage

  def initialize(stage, message)
    @stage = stage
    super(message)
  end
end

def with_g2a_failure_stage(stage)
  previous_stage = Thread.current[:g2a_failure_stage]
  Thread.current[:g2a_failure_stage] = stage
  yield
ensure
  Thread.current[:g2a_failure_stage] = previous_stage
end

def assert(condition, message)
  return if condition

  stage = Thread.current[:g2a_failure_stage]
  raise G2AValidationFailure.new(stage, message) if stage

  warn "error: #{message}"
  exit 1
end

def capture_g2a_failure
  yield
  nil
rescue G2AValidationFailure => failure
  failure
end

def assert_g2a_failure(expected_stage, label, expected_message: nil)
  failure = capture_g2a_failure { yield }
  with_g2a_failure_stage(:expectation) do
    assert(failure, "#{label} was accepted")
    assert(failure.stage == expected_stage,
           "#{label} failed at #{failure.stage.inspect}, expected #{expected_stage.inspect}: #{failure.message}")
    if expected_message
      assert(failure.message == expected_message,
             "#{label} failed with #{failure.message.inspect}, expected #{expected_message.inspect}")
    end
  end
  failure
end

def exits_with_status?(expected_status)
  original_stderr = $stderr
  File.open(File::NULL, "w") do |null|
    $stderr = null
    begin
      yield
      false
    rescue SystemExit => error
      error.status == expected_status
    ensure
      $stderr = original_stderr
    end
  end
end

def script(path)
  File.read(File.absolute_path(path) == path ? path : File.join(ROOT, path), encoding: "UTF-8")
end

def workflow_triggers(workflow_config)
  workflow_config["on"] || workflow_config[true] || {}
end

def workflow_runs_on_pull_request?(workflow_config)
  workflow_triggers(workflow_config).key?("pull_request")
end

def workflow_job_names(workflow_config)
  workflow_config.fetch("jobs").values.map { |job| job.fetch("name") }
end

def shell_array_values(body, array_name)
  match = body.match(/^#{Regexp.escape(array_name)}=\(\n(?<body>.*?)^\)$/m)
  assert(match, "missing shell array #{array_name}")
  match[:body].lines.map(&:strip).map do |line|
    quoted = line.match(/\A"(?<value>.*)"\z/)
    quoted[:value] if quoted
  end.compact
end

def assert_pinned_ref_file(path, label)
  ref = script(path)
  assert(ref.match?(/\A[0-9a-fA-F]{40}\n?\z/),
         "#{label} must contain a full 40-character commit SHA and at most one trailing newline")
end

def assert_pinned_ref_resolves_when_repo_exists(path, label, repo_path, repo_label)
  unless git_work_tree?(repo_path)
    return warn "warning: skipping #{label} resolve check because #{repo_label} checkout is missing at #{repo_path}"
  end

  ref = script(path).strip
  _stdout, stderr, status = Open3.capture3(
    "git",
    "-C",
    repo_path,
    "cat-file",
    "-e",
    "#{ref}^{commit}"
  )
  assert(status.success?, "#{label} must resolve to a commit in #{repo_label}: #{stderr.strip}")
end

def git_head(repo_path)
  stdout, stderr, status = Open3.capture3(
    "git",
    "-C",
    repo_path,
    "rev-parse",
    "HEAD"
  )
  assert(status.success?, "failed to read git HEAD in #{repo_path}: #{stderr.strip}")
  stdout.strip
end

def assert_repo_head_matches_pinned_ref(path, label, repo_path, repo_label)
  unless git_work_tree?(repo_path)
    return warn "warning: skipping #{label} HEAD check because #{repo_label} checkout is missing at #{repo_path}"
  end

  expected = script(path).strip
  actual = git_head(repo_path)
  assert(
    actual.casecmp(expected).zero?,
    "#{repo_label} checkout HEAD #{actual} must match #{label} #{expected}; local source checks must not use a different sibling checkout"
  )
end

def git_work_tree?(path)
  return false unless Dir.exist?(path)

  _stdout, _stderr, status = Open3.capture3(
    "git",
    "-C",
    path,
    "rev-parse",
    "--is-inside-work-tree"
  )
  status.success?
end

def android_repo_available?
  git_work_tree?(ANDROID_REPO)
end

def dirty_git_files(repo_path, paths)
  return [] unless git_work_tree?(repo_path)

  stdout, stderr, status = Open3.capture3(
    "git",
    "-C",
    repo_path,
    "status",
    "--porcelain",
    "--ignore-submodules=none",
    "--untracked-files=normal",
    "--",
    *paths
  )
  assert(status.success?, "failed to inspect dirty files in #{repo_path}: #{stderr.strip}")
  stdout.lines.map(&:strip).reject(&:empty?)
end

def assert_no_dirty_git_files(repo_path, label, paths)
  files = dirty_git_files(repo_path, paths)
  return if files.empty?

  warn "error: #{label} has dirty network files that would differ from a clean CI checkout:"
  files.each { |file| warn "  #{file}" }
  exit 1
end

def assert_dirty_git_files_behavior
  Dir.mktmpdir("mavio-dirty-git-files") do |repo|
    Open3.capture3("git", "-C", repo, "init")
    File.write(File.join(repo, "tracked.txt"), "clean\n")
    _stdout, stderr, status = Open3.capture3("git", "-C", repo, "add", "tracked.txt")
    assert(status.success?, "dirty git probe failed to add tracked file: #{stderr.strip}")
    _stdout, stderr, status = Open3.capture3(
      "git",
      "-C",
      repo,
      "-c",
      "user.name=Codex",
      "-c",
      "user.email=codex@example.invalid",
      "commit",
      "-m",
      "probe"
    )
    assert(status.success?, "dirty git probe failed to commit tracked file: #{stderr.strip}")

    File.write(File.join(repo, "tracked.txt"), "dirty\n")
    File.write(File.join(repo, "untracked.txt"), "new\n")
    dirty = dirty_git_files(repo, ["tracked.txt", "untracked.txt"])
    assert(dirty.any? { |line| line.include?("tracked.txt") },
           "dirty git probe must report modified tracked files")
    assert(dirty.any? { |line| line.include?("untracked.txt") },
           "dirty git probe must report untracked files")
  end
end

def assert_ios_dirty_path_coverage
  required_paths = [
    "Mavio/Networking",
    "Mavio/Requests",
    "Mavio/App/ContentView.swift",
    "Mavio/Domain/UserCore.swift",
    "MavioTests",
    "NetworkContractFixtures",
    "NetworkContractFixtures.sha256",
    "Packages/MavioNetwork",
    "Scripts",
    "Tools/MavioBackendSmoke"
  ]
  missing = required_paths - IOS_NETWORK_DIRTY_PATHS
  assert(missing.empty?, "iOS dirty-tree guard is missing network truth path(s): #{missing.join(", ")}")
end

def forbidden_ios_coverage_env_entries(workflow_config)
  entries = []
  if workflow_config.fetch("env", {}).is_a?(Hash)
    (workflow_config.fetch("env", {}).keys.map(&:to_s) & FORBIDDEN_IOS_COVERAGE_ENV_KEYS).each do |key|
      entries << "workflow env #{key}"
    end
    (workflow_config.fetch("env", {}).keys.map(&:to_s) & FORBIDDEN_WORKFLOW_STARTUP_ENV_KEYS).each do |key|
      entries << "workflow env #{key}"
    end
  end

  workflow_config.fetch("jobs", {}).each do |job_name, job|
    next unless job.is_a?(Hash)

    if job.fetch("env", {}).is_a?(Hash)
      (job.fetch("env", {}).keys.map(&:to_s) & FORBIDDEN_IOS_COVERAGE_ENV_KEYS).each do |key|
        entries << "job #{job_name} env #{key}"
      end
      (job.fetch("env", {}).keys.map(&:to_s) & FORBIDDEN_WORKFLOW_STARTUP_ENV_KEYS).each do |key|
        entries << "job #{job_name} env #{key}"
      end
    end

    job.fetch("steps", []).each do |step|
      next unless step.is_a?(Hash) && step.fetch("env", {}).is_a?(Hash)

      step_name = step.fetch("name", "unnamed step")
      (step.fetch("env", {}).keys.map(&:to_s) & FORBIDDEN_IOS_COVERAGE_ENV_KEYS).each do |key|
        entries << "job #{job_name} step #{step_name} env #{key}"
      end
      (step.fetch("env", {}).keys.map(&:to_s) & FORBIDDEN_WORKFLOW_STARTUP_ENV_KEYS).each do |key|
        entries << "job #{job_name} step #{step_name} env #{key}"
      end
    end
  end
  entries
end

def assert_no_forbidden_ios_coverage_env(workflow_config, path)
  entries = forbidden_ios_coverage_env_entries(workflow_config)
  assert(
    entries.empty?,
    "#{path} must not override iOS coverage policy through workflow env: #{entries.join(", ")}"
  )
end

def network_contract_fixture_env_override_entries(workflow_config)
  entries = []
  expected_fixture_root = "${{ github.workspace }}/mavio_ios/NetworkContractFixtures"

  if workflow_config.fetch("env", {}).is_a?(Hash) &&
     workflow_config.fetch("env", {}).key?("MAVIO_NETWORK_CONTRACT_FIXTURES")
    entries << "workflow env MAVIO_NETWORK_CONTRACT_FIXTURES"
  end

  workflow_config.fetch("jobs", {}).each do |job_name, job|
    next unless job.is_a?(Hash)

    if job.fetch("env", {}).is_a?(Hash) &&
       job.fetch("env", {}).key?("MAVIO_NETWORK_CONTRACT_FIXTURES")
      entries << "job #{job_name} env MAVIO_NETWORK_CONTRACT_FIXTURES"
    end

    job.fetch("steps", []).each do |step|
      next unless step.is_a?(Hash)
      env = step.fetch("env", {})
      next unless env.is_a?(Hash) && env.key?("MAVIO_NETWORK_CONTRACT_FIXTURES")

      run = step.fetch("run", "").to_s
      step_name = step.fetch("name", "unnamed step")
      allowed_contract_runner =
        run.include?("run-network-unit-tests.sh") ||
        run.include?("run-cross-platform-network-tests.sh")
      if !allowed_contract_runner || env.fetch("MAVIO_NETWORK_CONTRACT_FIXTURES") != expected_fixture_root
        entries << "job #{job_name} step #{step_name} env MAVIO_NETWORK_CONTRACT_FIXTURES"
      end
    end
  end
  entries
end

def assert_no_network_contract_fixture_env_override(workflow_config, path)
  entries = network_contract_fixture_env_override_entries(workflow_config)
  assert(
    entries.empty?,
    "#{path} must not redirect shared network contract fixtures through workflow env: #{entries.join(", ")}"
  )
end

def persistent_env_mutation_entries(workflow_config)
  entries = []
  workflow_config.fetch("jobs", {}).each do |job_name, job|
    next unless job.is_a?(Hash)

    job.fetch("steps", []).each do |step|
      next unless step.is_a?(Hash) && step.key?("run")

      run = step.fetch("run").to_s
      step_name = step.fetch("name", "unnamed step")
      if run.include?("GITHUB_ENV") || run.include?("GITHUB_PATH") || run.include?("BASH_ENV")
        entries << "job #{job_name} step #{step_name} mutates persistent shell environment"
      end

      normalized = run.gsub(/[$"\x27\{\}\s]/, "")
      synthesized = %w[GITHUB_ENV GITHUB_PATH BASH_ENV].any? { |token| normalized.include?(token) }
      dynamic = run.match?(/\$\{![A-Za-z_][A-Za-z0-9_]*\}/) || run.match?(/(?:^|\s)(?:eval|printf\s+-v)\b/)
      language_env = run.match?(/\b(?:ruby|python3?|node|perl)\b/) &&
        run.match?(/(?:ENV\[|process\.env|os\.environ|GITHUB|BASH_ENV|GITHUB_ENV|GITHUB_PATH)/)
      inline_interpreter = run.match?(/\b(?:ruby|python3?|node|perl)\b\s+(?:-[A-Za-z]*e\b|<<)/)
      entries << "job #{job_name} step #{step_name} synthesizes persistent shell environment variables" if synthesized || dynamic
      entries << "job #{job_name} step #{step_name} uses language-level environment access" if language_env
      entries << "job #{job_name} step #{step_name} uses inline script interpreter" if inline_interpreter
    end
  end
  entries
end

def assert_no_persistent_env_mutation(workflow_config, path)
  entries = persistent_env_mutation_entries(workflow_config)
  assert(
    entries.empty?,
    "#{path} must not mutate or synthesize persistent shell environment: #{entries.join(", ")}"
  )
end

def validator_android_repo_override_entries(workflow_config)
  entries = []
  expected_runner_repo = "${{ github.workspace }}/mavio_android"
  if workflow_config.fetch("env", {}).is_a?(Hash) &&
     workflow_config.fetch("env", {}).keys.map(&:to_s).include?("MAVIO_ANDROID_REPO")
    entries << "workflow env MAVIO_ANDROID_REPO"
  end

  workflow_config.fetch("jobs", {}).each do |job_name, job|
    next unless job.is_a?(Hash)

    job_has_validator = job.fetch("steps", []).any? do |step|
      step.is_a?(Hash) && step.fetch("run", "").to_s.include?("validate-network-ci-config.rb")
    end
    job_has_runner = job.fetch("steps", []).any? do |step|
      next false unless step.is_a?(Hash)

      run = step.fetch("run", "").to_s
      run.include?("run-network-unit-tests.sh") ||
        run.include?("run-network-coverage.sh") ||
        run.include?("run-cross-platform-network-tests.sh")
    end
    if job_has_validator &&
       job.fetch("env", {}).is_a?(Hash) &&
       job.fetch("env", {}).keys.map(&:to_s).include?("MAVIO_ANDROID_REPO")
      entries << "job #{job_name} env MAVIO_ANDROID_REPO"
    end
    if job_has_runner &&
       job.fetch("env", {}).is_a?(Hash) &&
       job.fetch("env", {}).key?("MAVIO_ANDROID_REPO") &&
       job.fetch("env", {}).fetch("MAVIO_ANDROID_REPO") != expected_runner_repo
      entries << "job #{job_name} env MAVIO_ANDROID_REPO"
    end

    job.fetch("steps", []).each do |step|
      next unless step.is_a?(Hash)
      run = step.fetch("run", "").to_s
      next unless run.include?("validate-network-ci-config.rb")

      step_name = step.fetch("name", "unnamed step")
      env_keys = step.fetch("env", {}).keys.map(&:to_s)
      entries << "job #{job_name} step #{step_name} env MAVIO_ANDROID_REPO" if env_keys.include?("MAVIO_ANDROID_REPO")
      entries << "job #{job_name} step #{step_name} run MAVIO_ANDROID_REPO" if run.include?("MAVIO_ANDROID_REPO")
    end

    job.fetch("steps", []).each do |step|
      next unless step.is_a?(Hash)

      run = step.fetch("run", "").to_s
      next unless run.include?("run-network-unit-tests.sh") ||
                  run.include?("run-network-coverage.sh") ||
                  run.include?("run-cross-platform-network-tests.sh")

      step_name = step.fetch("name", "unnamed step")
      env = step.fetch("env", {})
      next unless env.is_a?(Hash)

      if env.key?("MAVIO_ANDROID_REPO") && env.fetch("MAVIO_ANDROID_REPO") != expected_runner_repo
        entries << "job #{job_name} step #{step_name} env MAVIO_ANDROID_REPO"
      end
      entries << "job #{job_name} step #{step_name} run MAVIO_ANDROID_REPO" if run.include?("MAVIO_ANDROID_REPO")
    end
  end
  entries
end

def assert_no_validator_android_repo_override(workflow_config, path)
  entries = validator_android_repo_override_entries(workflow_config)
  assert(
    entries.empty?,
    "#{path} must not override MAVIO_ANDROID_REPO for the network CI validator: #{entries.join(", ")}"
  )
end

def assert_forbidden_ios_coverage_env_behavior
  base = {
    "jobs" => {
      "ios-coverage" => {
        "steps" => [
          {
            "name" => "Collect iOS network coverage",
            "env" => { "MAVIO_SKIP_ANDROID" => "1" }
          }
        ]
      }
    }
  }
  assert(forbidden_ios_coverage_env_entries(base).empty?,
         "coverage env probe must allow non-policy workflow environment")

  top = Marshal.load(Marshal.dump(base))
  top["env"] = { "MAVIO_IOS_APP_COVERAGE_MIN_PERCENT" => "0" }
  assert(forbidden_ios_coverage_env_entries(top).include?("workflow env MAVIO_IOS_APP_COVERAGE_MIN_PERCENT"),
         "coverage env probe must detect workflow-level threshold downgrades")

  job = Marshal.load(Marshal.dump(base))
  job["jobs"]["ios-coverage"]["env"] = { "MAVIO_IOS_PACKAGE_COVERAGE_MIN_PERCENT" => "0" }
  assert(forbidden_ios_coverage_env_entries(job).include?("job ios-coverage env MAVIO_IOS_PACKAGE_COVERAGE_MIN_PERCENT"),
         "coverage env probe must detect job-level threshold downgrades")

  step = Marshal.load(Marshal.dump(base))
  step["jobs"]["ios-coverage"]["steps"][0]["env"]["MAVIO_IOS_APP_CRITICAL_COVERAGE_PATTERNS"] = "Mavio/Networking/AppNetworkEnvironmentProvider.swift"
  assert(
    forbidden_ios_coverage_env_entries(step).include?(
      "job ios-coverage step Collect iOS network coverage env MAVIO_IOS_APP_CRITICAL_COVERAGE_PATTERNS"
    ),
    "coverage env probe must detect step-level critical pattern downgrades"
  )

  path_injection = Marshal.load(Marshal.dump(base))
  path_injection["jobs"]["ios-coverage"]["steps"][0]["env"]["PATH"] = "/tmp/greenwash"
  assert(
    forbidden_ios_coverage_env_entries(path_injection).include?(
      "job ios-coverage step Collect iOS network coverage env PATH"
    ),
    "coverage env probe must detect step-level PATH injection"
  )
end

def assert_network_contract_fixture_env_override_behavior
  base = {
    "jobs" => {
      "android-unit" => {
        "steps" => [
          {
            "name" => "Run Android JVM network tests",
            "env" => {
              "MAVIO_NETWORK_CONTRACT_FIXTURES" => "${{ github.workspace }}/mavio_ios/NetworkContractFixtures"
            },
            "run" => "Scripts/run-network-unit-tests.sh"
          }
        ]
      }
    }
  }
  assert(network_contract_fixture_env_override_entries(base).empty?,
         "fixture env probe must allow canonical contract fixture root on synchronized Android runner step")

  top = Marshal.load(Marshal.dump(base))
  top["env"] = { "MAVIO_NETWORK_CONTRACT_FIXTURES" => "/tmp/spoofed" }
  assert(
    network_contract_fixture_env_override_entries(top).include?("workflow env MAVIO_NETWORK_CONTRACT_FIXTURES"),
    "fixture env probe must detect workflow-level fixture redirection"
  )

  job = Marshal.load(Marshal.dump(base))
  job["jobs"]["android-unit"]["env"] = { "MAVIO_NETWORK_CONTRACT_FIXTURES" => "/tmp/spoofed" }
  assert(
    network_contract_fixture_env_override_entries(job).include?("job android-unit env MAVIO_NETWORK_CONTRACT_FIXTURES"),
    "fixture env probe must detect job-level fixture redirection"
  )

  wrong_step = Marshal.load(Marshal.dump(base))
  wrong_step["jobs"]["android-unit"]["steps"][0]["env"]["MAVIO_NETWORK_CONTRACT_FIXTURES"] = "/tmp/spoofed"
  assert(
    network_contract_fixture_env_override_entries(wrong_step).include?(
      "job android-unit step Run Android JVM network tests env MAVIO_NETWORK_CONTRACT_FIXTURES"
    ),
    "fixture env probe must reject non-canonical fixture root on runner steps"
  )
end

def assert_persistent_env_mutation_behavior
  workflow_config = {
    "jobs" => {
      "ios-coverage" => {
        "steps" => [
          {
            "name" => "Poison coverage",
            "run" => "echo 'MAVIO_IOS_APP_COVERAGE_MIN_PERCENT=0' >> \"$GITHUB_ENV\""
          }
        ]
      }
    }
  }
  assert(
    persistent_env_mutation_entries(workflow_config).include?("job ios-coverage step Poison coverage mutates persistent shell environment"),
    "persistent env mutation probe must reject GITHUB_ENV writes"
  )

  synthesized = {
    "jobs" => {
      "ios-coverage" => {
        "steps" => [
          {
            "name" => "Poison coverage dynamically",
            "run" => "n=ENV\nprintf -v k 'GITHUB_%s' \"$n\"\neval \"echo x >> \\\"\\$$k\\\"\""
          }
        ]
      }
    }
  }
  assert(
    persistent_env_mutation_entries(synthesized).include?(
      "job ios-coverage step Poison coverage dynamically synthesizes persistent shell environment variables"
    ),
    "persistent env mutation probe must reject dynamic GITHUB_ENV synthesis"
  )

  language = {
    "jobs" => {
      "ios-coverage" => {
        "steps" => [
          {
            "name" => "Poison coverage through Ruby",
            "run" => 'ruby -e "File.open(ENV[\"GITHUB\"+\"_\"+\"ENV\"], \"a\") { |f| f.puts \"MAVIO_IOS_APP_COVERAGE_MIN_PERCENT=0\" }"'
          }
        ]
      }
    }
  }
  assert(
    persistent_env_mutation_entries(language).include?(
      "job ios-coverage step Poison coverage through Ruby uses language-level environment access"
    ),
    "persistent env mutation probe must reject language-level GITHUB_ENV synthesis"
  )

  obfuscated_language = {
    "jobs" => {
      "ios-coverage" => {
        "steps" => [
          {
            "name" => "Poison coverage through obfuscated Ruby",
            "run" => 'ruby -e "k=[71,73,84,72,85,66,95,69,78,86].pack(\"C*\"); File.open(ENV[k], \"a\") { |f| f.puts \"MAVIO_IOS_APP_COVERAGE_MIN_PERCENT=0\" }"'
          }
        ]
      }
    }
  }
  assert(
    persistent_env_mutation_entries(obfuscated_language).include?(
      "job ios-coverage step Poison coverage through obfuscated Ruby uses inline script interpreter"
    ),
    "persistent env mutation probe must reject inline interpreter obfuscation"
  )

  perl_language = {
    "jobs" => {
      "ios-coverage" => {
        "steps" => [
          {
            "name" => "Poison coverage through Perl",
            "run" => 'perl -e "$k = q(GITHUB_ENV); open my $fh, q(>>), $ENV{$k}; print $fh qq(MAVIO_IOS_APP_COVERAGE_MIN_PERCENT=0\n)"'
          }
        ]
      }
    }
  }
  assert(
    persistent_env_mutation_entries(perl_language).include?(
      "job ios-coverage step Poison coverage through Perl uses language-level environment access"
    ),
    "persistent env mutation probe must reject Perl ENV access"
  )
end

def conditional_required_job_entries(workflow_config, required_job_names)
  workflow_config.fetch("jobs", {}).each_with_object([]) do |(job_name, job), entries|
    next unless required_job_names.include?(job_name)
    next unless job.is_a?(Hash)

    entries << "job #{job_name} if" if job.key?("if")
    entries << "job #{job_name} continue-on-error" if job.key?("continue-on-error")
  end
end

def assert_no_conditional_required_jobs(workflow_config, path, required_job_names)
  entries = conditional_required_job_entries(workflow_config, required_job_names)
  assert(
    entries.empty?,
    "#{path} required jobs must not be conditionally skipped: #{entries.join(", ")}"
  )
end

def assert_conditional_required_job_behavior
  workflow_config = {
    "jobs" => {
      "ios-coverage" => {
        "if" => "${{ false }}",
        "steps" => []
      },
      "docs-only" => {
        "if" => "${{ false }}",
        "steps" => []
      }
    }
  }
  assert(
    conditional_required_job_entries(workflow_config, ["ios-coverage"]).include?("job ios-coverage if"),
    "required job probe must reject job-level if on required checks"
  )
  workflow_config["jobs"]["ios-coverage"].delete("if")
  workflow_config["jobs"]["ios-coverage"]["continue-on-error"] = true
  assert(
    conditional_required_job_entries(workflow_config, ["ios-coverage"]).include?("job ios-coverage continue-on-error"),
    "required job probe must reject job-level continue-on-error on required checks"
  )
  assert(
    conditional_required_job_entries(workflow_config, ["android-unit"]).empty?,
    "required job probe must ignore non-required conditional jobs"
  )
end

def assert_allowed_uses_step_behavior
  allowed = {
    "Checkout iOS repo" => "actions/checkout",
    "Upload logs" => "actions/upload-artifact"
  }
  valid_steps = [
    { "name" => "Checkout iOS repo", "uses" => "actions/checkout@#{"a" * 40}" },
    { "name" => "Upload logs", "uses" => "actions/upload-artifact@#{"b" * 40}" }
  ]
  assert(
    uses_step_entries(valid_steps, "network-unit.yml", "ios-unit", allowed).empty?,
    "uses-step probe must accept the reviewed action surface"
  )

  shadow_checkout = valid_steps + [
    { "name" => "Shadow checkout", "uses" => "actions/checkout@#{"c" * 40}" }
  ]
  assert(
    uses_step_entries(shadow_checkout, "network-unit.yml", "ios-unit", allowed).any? do |entry|
      entry.include?("step Shadow checkout uses unreviewed action")
    end,
    "uses-step probe must reject unreviewed extra checkout steps"
  )

  wrong_action = [
    { "name" => "Checkout iOS repo", "uses" => "actions/cache@#{"a" * 40}" },
    { "name" => "Upload logs", "uses" => "actions/upload-artifact@#{"b" * 40}" }
  ]
  assert(
    uses_step_entries(wrong_action, "network-unit.yml", "ios-unit", allowed).any? do |entry|
      entry.include?("step Checkout iOS repo uses actions/cache, expected actions/checkout")
    end,
    "uses-step probe must reject reviewed step names backed by the wrong action"
  )

  duplicate_checkout = valid_steps + [
    { "name" => "Checkout iOS repo", "uses" => "actions/checkout@#{"c" * 40}" }
  ]
  assert(
    uses_step_entries(duplicate_checkout, "network-unit.yml", "ios-unit", allowed).any? do |entry|
      entry.include?("step Checkout iOS repo expected exactly once, found 2")
    end,
    "uses-step probe must reject duplicate reviewed checkout steps"
  )
end

def assert_validator_android_repo_override_behavior
  workflow_config = {
    "jobs" => {
      "ci-config" => {
        "steps" => [
          {
            "name" => "Validate network CI configuration",
            "env" => { "MAVIO_ANDROID_REPO" => "/tmp/missing" },
            "run" => "ruby Scripts/validate-network-ci-config.rb"
          }
        ]
      }
    }
  }
  assert(
    validator_android_repo_override_entries(workflow_config).include?(
      "job ci-config step Validate network CI configuration env MAVIO_ANDROID_REPO"
    ),
    "validator env probe must reject MAVIO_ANDROID_REPO override"
  )

  job_env = {
    "jobs" => {
      "ci-config" => {
        "env" => { "MAVIO_ANDROID_REPO" => "/tmp/missing" },
        "steps" => [
          {
            "name" => "Validate network CI configuration",
            "run" => "ruby Scripts/validate-network-ci-config.rb"
          }
        ]
      }
    }
  }
  assert(
    validator_android_repo_override_entries(job_env).include?("job ci-config env MAVIO_ANDROID_REPO"),
    "validator env probe must reject job-level MAVIO_ANDROID_REPO override"
  )

  run_env = {
    "jobs" => {
      "ci-config" => {
        "steps" => [
          {
            "name" => "Validate network CI configuration",
            "run" => "MAVIO_ANDROID_REPO=/tmp/missing ruby Scripts/validate-network-ci-config.rb"
          }
        ]
      }
    }
  }
  assert(
    validator_android_repo_override_entries(run_env).include?(
      "job ci-config step Validate network CI configuration run MAVIO_ANDROID_REPO"
    ),
    "validator env probe must reject inline MAVIO_ANDROID_REPO override"
  )

  runner_env = {
    "jobs" => {
      "android-unit" => {
        "steps" => [
          {
            "name" => "Run Android JVM network tests",
            "env" => { "MAVIO_ANDROID_REPO" => "/tmp/missing" },
            "run" => "Scripts/run-network-unit-tests.sh"
          }
        ]
      }
    }
  }
  assert(
    validator_android_repo_override_entries(runner_env).include?(
      "job android-unit step Run Android JVM network tests env MAVIO_ANDROID_REPO"
    ),
    "validator env probe must reject runner-step MAVIO_ANDROID_REPO override"
  )

  runner_job_env = {
    "jobs" => {
      "android-unit" => {
        "env" => { "MAVIO_ANDROID_REPO" => "/tmp/missing" },
        "steps" => [
          {
            "name" => "Run Android JVM network tests",
            "run" => "Scripts/run-network-unit-tests.sh"
          }
        ]
      }
    }
  }
  assert(
    validator_android_repo_override_entries(runner_job_env).include?("job android-unit env MAVIO_ANDROID_REPO"),
    "validator env probe must reject runner job-level MAVIO_ANDROID_REPO override"
  )
end

def assert_android_ref_pin_step_gate_behavior
  valid_step = {
    "name" => "Read Android ref pin",
    "id" => "android_pin",
    "shell" => "/bin/sh -e {0}",
    "run" => ANDROID_REF_PIN_RUN_COMMAND
  }
  assert(
    !exits_with_status?(1) do
      assert_required_run_gate(
        valid_step,
        "network-unit.yml",
        "Read Android ref pin",
        ANDROID_REF_PIN_RUN_COMMAND
      )
    end,
    "Android ref pin gate probe must accept the reviewed exact command"
  )

  mutated_step = valid_step.merge(
    "run" => "#{ANDROID_REF_PIN_RUN_COMMAND}\necho \"android_ref=#{"f" * 40}\" >> \"$GITHUB_OUTPUT\"\n"
  )
  assert(
    exits_with_status?(1) do
      assert_required_run_gate(
        mutated_step,
        "network-unit.yml",
        "Read Android ref pin",
        ANDROID_REF_PIN_RUN_COMMAND
      )
    end,
    "Android ref pin gate probe must reject command injection after the reviewed output"
  )

  default_shell_step = valid_step.reject { |key, _| key == "shell" }
  assert(
    exits_with_status?(1) do
      assert_required_run_gate(
        default_shell_step,
        "network-unit.yml",
        "Read Android ref pin",
        ANDROID_REF_PIN_RUN_COMMAND
      )
    end,
    "Android ref pin gate probe must reject default GitHub shell"
  )
end

def skip_android_repo_assertion(name)
  warn "warning: skipping #{name} because mavio_android checkout is missing at #{ANDROID_REPO}"
end

def extract_shell_function(body, name)
  match = body.match(/^#{Regexp.escape(name)}\(\) \{\n.*?^\}/m)
  assert(match, "missing shell function #{name}")
  match[0]
end

def g2a_probe_environment(tmpdir, overrides = {})
  home = File.join(tmpdir, "home")
  FileUtils.mkdir_p(home)
  {
    "HOME" => home,
    "TMPDIR" => tmpdir,
    "PATH" => G2A_SYSTEM_PATH,
    "LC_ALL" => "C",
    "MAVIO_TEST_LOG_DIR" => File.join(tmpdir, "logs")
  }.merge(overrides)
end

def capture_g2a_script(script_path, *arguments, tmpdir:, env: {})
  Open3.capture3(
    g2a_probe_environment(tmpdir, env),
    G2A_BASH, "--noprofile", "--norc", script_path, *arguments,
    stdin_data: "",
    unsetenv_others: true
  )
end

def runtime_package_filters(script_path, tmpdir:, label:, env: {})
  stdout, stderr, status = capture_g2a_script(
    script_path,
    "__ios_package_required_swift_test_filters",
    tmpdir: tmpdir,
    env: env
  )
  with_g2a_failure_stage(:capture) do
    assert(status.success?, "#{label} hidden package registry failed: #{stdout}\n#{stderr}")
  end
  identities = stdout.lines.map(&:strip).reject(&:empty?)
  with_g2a_failure_stage(:identity) do
    validate_required_test_identities(identities, label)
  end
end

def runtime_shell_function(script_path, name, tmpdir:, label:, env: {})
  command = <<~'BASH'
    target_function=$1
    set -- __run_phase builtin declare -f -- "$target_function"
    . "$0"
  BASH
  stdout, stderr, status = Open3.capture3(
    g2a_probe_environment(tmpdir, env),
    G2A_BASH, "--noprofile", "--norc", "-c", command, script_path, name,
    stdin_data: "",
    unsetenv_others: true
  )
  with_g2a_failure_stage(:capture) do
    assert(status.success?, "#{label} effective function #{name} failed: #{stdout}\n#{stderr}")
    declaration_pattern = /\A#{Regexp.escape(name)} \(\) \n\{ \n.*\n\}\n?\z/m
    assert(stdout.match?(declaration_pattern),
           "#{label} effective function #{name} contained output outside its Bash declaration")
  end
  stdout
end

def write_g2a_runner_fixture(source, runner_name:, override:, tmpdir:, label:)
  fixture_source = if override.empty?
                     source
                   else
                     replace_registry_mutation_source_once(
                       source,
                       G2A_DISPATCH_MARKER,
                       "#{override}\n#{G2A_DISPATCH_MARKER}",
                       "#{label} dispatcher insertion"
                     )
                   end
  scripts_dir = File.join(tmpdir, "mavio_ios", "Scripts")
  FileUtils.mkdir_p(scripts_dir)
  fixture_path = File.join(scripts_dir, runner_name)
  File.write(fixture_path, fixture_source)
  _stdout, stderr, status = Open3.capture3(
    G2A_BASH, "--noprofile", "--norc", "-n", fixture_path,
    stdin_data: ""
  )
  with_g2a_failure_stage(:syntax) do
    assert(status.success?, "#{label} fixture is invalid Bash: #{stderr}")
  end
  fixture_path
end

def run_g2a_phase(script_path, phase, tmpdir:, env: {})
  capture_g2a_script(script_path, "__run_phase", phase, tmpdir: tmpdir, env: env)
end

def run_g2a_phase_in_calling_shell(script_path, phase, spoofed_fixture_root:, tmpdir:, env: {})
  command = <<~'BASH'
    runner_path=$1
    phase_name=$2
    spoofed_fixture_root=$3
    export MAVIO_NETWORK_CONTRACT_FIXTURES="$spoofed_fixture_root"
    set -- __run_phase true
    . "$runner_path"
    "$phase_name"
    if [[ "$MAVIO_NETWORK_CONTRACT_FIXTURES" != "$spoofed_fixture_root" ]]; then
      printf 'error: %s leaked MAVIO_NETWORK_CONTRACT_FIXTURES=%s into its calling shell\n' \
        "$phase_name" "$MAVIO_NETWORK_CONTRACT_FIXTURES" >&2
      exit 1
    fi
  BASH
  Open3.capture3(
    g2a_probe_environment(tmpdir, env),
    G2A_BASH, "--noprofile", "--norc", "-c", command,
    "g2a-same-shell", script_path, phase, spoofed_fixture_root,
    stdin_data: "",
    unsetenv_others: true
  )
end

def runtime_app_registry_from_override(registry, override, tmpdir:, label:, env: {})
  fixture = write_g2a_runner_fixture(
    registry.fetch(:runner_source),
    runner_name: registry.fetch(:runner_name),
    override: override,
    tmpdir: tmpdir,
    label: label
  )
  effective_function = runtime_shell_function(
    fixture,
    registry.fetch(:function_name),
    tmpdir: tmpdir,
    label: label,
    env: env
  )
  parse_required_test_registry(effective_function, format: :ruby_map, label: label)
end

def extract_braced_declaration(body, marker, label)
  start = body.index(marker)
  assert(start, "missing #{label}")
  brace = body.index("{", start)
  assert(brace, "missing body for #{label}")

  depth = 0
  (brace...body.length).each do |index|
    case body[index]
    when "{"
      depth += 1
    when "}"
      depth -= 1
      return body[brace..index] if depth.zero?
    end
  end

  assert(false, "unclosed body for #{label}")
end

def ripper_plain_string(node, label)
  content = node&.length == 2 && node.first == :string_literal ? node.fetch(1) : nil
  token = content&.length == 2 && content.first == :string_content ? content.fetch(1) : nil
  position = token&.length == 3 && token.first == :@tstring_content ? token.fetch(2) : nil
  valid_position = position.is_a?(Array) && position.length == 2 && position.all? { |value| value.is_a?(Integer) }
  assert(valid_position && token.fetch(1).is_a?(String),
         "#{label} must be a plain non-interpolated string literal")
  token.fetch(1)
end

def ripper_hash_entries(node, label)
  assert(node&.first == :hash, "#{label} must be a Ruby hash literal")
  associations = node.dig(1, 1) || []
  entries = associations.map do |association|
    assert(association&.first == :assoc_new, "#{label} contains a malformed hash entry")
    key = ripper_plain_string(association.fetch(1), "#{label} key")
    [key, association.fetch(2)]
  end
  key_counts = entries.each_with_object(Hash.new(0)) { |(key, _value), counts| counts[key] += 1 }
  duplicate_key = key_counts.find { |_key, count| count > 1 }&.first
  assert(!duplicate_key, "#{label} contains duplicate key #{duplicate_key}")
  entries
end

def validate_required_test_identities(identities, label)
  malformed = identities.find do |identity|
    !identity.match?(/\A[A-Za-z_]\w*\/test[A-Za-z0-9_]+(?:\(\))?\z/)
  end
  assert(!malformed, "#{label} contains malformed required-test identity #{malformed.inspect}")

  counts = identities.each_with_object(Hash.new(0)) { |identity, result| result[identity] += 1 }
  duplicate = counts.find { |_identity, count| count > 1 }&.first
  assert(!duplicate, "#{label} contains duplicate required-test identity #{duplicate}")

  display_counts = identities.each_with_object(Hash.new(0)) do |identity, result|
    result[identity.split("/", 2).fetch(1)] += 1
  end
  duplicate_display_name = display_counts.find { |_test_name, count| count > 1 }&.first
  assert(!duplicate_display_name, "#{label} contains duplicate required-test display name #{duplicate_display_name}")
  identities
end

def embedded_ruby_program(source, label)
  pattern = /ruby -rjson -e '\n(?<program>.*?)^[ \t]*'[ \t]*;?\n/m
  programs = source.to_enum(:scan, pattern).map { Regexp.last_match[:program] }
  assert(programs.length == 1,
         "#{label} must contain exactly one ruby -rjson -e program, found #{programs.length}")
  programs.first
end

def walk_ripper_ast(node, &block)
  return unless node.is_a?(Array)

  yield node if node.first.is_a?(Symbol)
  node.each { |child| walk_ripper_ast(child, &block) if child.is_a?(Array) }
end

def walk_ripper_ast_with_ancestors(node, ancestors = [], &block)
  return unless node.is_a?(Array)

  yield node, ancestors if node.first.is_a?(Symbol)
  node.each do |child|
    walk_ripper_ast_with_ancestors(child, ancestors + [node], &block) if child.is_a?(Array)
  end
end

def ripper_local_assignment?(node, name)
  node&.first == :assign &&
    node.dig(1, 0) == :var_field &&
    node.dig(1, 1, 0) == :@ident &&
    node.dig(1, 1, 1) == name
end

def ripper_local_assignment_name(node)
  return unless node&.first == :assign && node.dig(1, 0) == :var_field && node.dig(1, 1, 0) == :@ident

  node.dig(1, 1, 1)
end

def ripper_ast_contains_identifier?(node, name)
  return false unless node.is_a?(Array)
  return true if node.first == :@ident && node.fetch(1) == name

  node.any? { |child| child.is_a?(Array) && ripper_ast_contains_identifier?(child, name) }
end

def ripper_ast_without_positions(node)
  return :position if node.is_a?(Array) && node.length == 2 && node.all? { |value| value.is_a?(Integer) }
  return node unless node.is_a?(Array)

  node.map { |child| ripper_ast_without_positions(child) }
end

def ripper_required_tests_seen_write?(node)
  expected = nil
  expected_program = Ripper.sexp(%q{required_tests = {}
  lambda do |node, current_suite|
    required_tests.fetch(current_suite)[node["name"]] = true
  end})
  walk_ripper_ast(expected_program) do |candidate|
    expected = candidate if candidate.first == :assign && candidate.dig(1, 0) == :aref_field
  end
  ripper_ast_without_positions(node) == ripper_ast_without_positions(expected)
end

def ripper_required_tests_membership_read?(node)
  return false unless node&.first == :method_add_arg && node.dig(1, 0) == :call && node.dig(1, 3, 1) == "key?"

  expected = nil
  expected_program = Ripper.sexp(%q{required_tests = {}
  lambda do |node, current_suite|
    required_tests.fetch(current_suite, {}).key?(node["name"])
  end})
  walk_ripper_ast(expected_program) do |candidate|
    if candidate.first == :method_add_arg && candidate.dig(1, 0) == :call && candidate.dig(1, 3, 1) == "key?"
      expected = candidate
    end
  end
  ripper_ast_without_positions(node) == ripper_ast_without_positions(expected)
end

def ripper_required_tests_flat_map_read?(node)
  return false unless node&.first == :method_add_block && node.dig(1, 0) == :call && node.dig(1, 3, 1) == "flat_map"

  expected = nil
  expected_program = Ripper.sexp(%q{required_tests = {}
  required_tests.flat_map { |suite, tests| tests.select { |_name, seen| !seen }.keys.map { |test| "#{suite}.#{test}" } }
  })
  walk_ripper_ast(expected_program) do |candidate|
    if candidate.first == :method_add_block && candidate.dig(1, 0) == :call && candidate.dig(1, 3, 1) == "flat_map"
      expected = candidate
    end
  end
  ripper_ast_without_positions(node) == ripper_ast_without_positions(expected)
end

def ripper_walk_lambda_assignment?(node)
  return false unless ripper_local_assignment_name(node) == "walk"

  expression = node.fetch(2)
  lambda_call = expression&.first == :method_add_block ? expression.fetch(1) : nil
  block = expression&.first == :method_add_block ? expression.fetch(2) : nil
  parameters = block&.first == :do_block ? block.dig(1, 1, 1) : nil
  parameter_names = Array(parameters).map { |parameter| parameter&.first == :@ident ? parameter.fetch(1) : nil }
  lambda_call&.first == :method_add_arg &&
    lambda_call.dig(1, 0) == :fcall &&
    lambda_call.dig(1, 1, 0) == :@ident &&
    lambda_call.dig(1, 1, 1) == "lambda" &&
    parameter_names == %w[node current_suite]
end

def ripper_ast_contains_node?(root, target)
  return false unless root.is_a?(Array)
  return true if root.equal?(target)

  root.any? { |child| child.is_a?(Array) && ripper_ast_contains_node?(child, target) }
end

def ripper_expected_seen_marker_condition
  condition = nil
  program = Ripper.sexp(%q{required_tests = {}
  walk = lambda do |node, current_suite|
    if false
    elsif node["nodeType"] == "Test Case" &&
        current_suite &&
        required_tests.fetch(current_suite, {}).key?(node["name"])
      nil
    end
  end})
  walk_ripper_ast(program) do |candidate|
    condition = candidate.fetch(1) if candidate.first == :elsif
  end
  condition
end

def ripper_seen_marker_context?(node, ancestors)
  under_walk_lambda = ancestors.any? { |ancestor| ripper_walk_lambda_assignment?(ancestor) }
  under_expected_branch = ancestors.any? do |ancestor|
    ancestor.first == :elsif &&
      ripper_ast_contains_node?(ancestor.fetch(2), node) &&
      ripper_ast_without_positions(ancestor.fetch(1)) ==
        ripper_ast_without_positions(ripper_expected_seen_marker_condition)
  end
  under_walk_lambda && under_expected_branch
end

def ripper_identifier_node_ids(node, name)
  ids = []
  walk_ripper_ast(node) do |candidate|
    ids << candidate.object_id if candidate.first == :@ident && candidate.fetch(1) == name
  end
  ids
end

def ripper_unapproved_required_tests_call?(node)
  return false unless node&.first == :call

  method = node.dig(3, 1)
  allowed_reads = %w[fetch flat_map key?]
  ripper_ast_contains_identifier?(node.fetch(1), "required_tests") && !allowed_reads.include?(method)
end

def parse_required_test_registry(source, format:, label:)
  identities = with_g2a_failure_stage(:parser) do
    case format
               when :ruby_map
                 program = embedded_ruby_program(source, label)
                 sexp = Ripper.sexp(program)
                 assert(sexp, "#{label} contains malformed embedded Ruby")
                 assignments = []
                 writes = []
                 unapproved_calls = []
                 required_tests_references = []
                 accepted_required_tests_references = []
                 seen_marker_writes = []
                 walk_ripper_ast_with_ancestors(sexp) do |node, ancestors|
                   if node.first == :@ident && node.fetch(1) == "required_tests"
                     required_tests_references << node.object_id
                   end
                   assignments << node if ripper_local_assignment?(node, "required_tests")
                   if %i[assign opassign massign].include?(node.first) &&
                       ripper_ast_contains_identifier?(node.fetch(1), "required_tests")
                     writes << node
                   end
                   unapproved_calls << node if ripper_unapproved_required_tests_call?(node)
                   if ripper_required_tests_seen_write?(node)
                     seen_marker_writes << [node, ancestors]
                   end
                   if ripper_required_tests_membership_read?(node) ||
                       ripper_required_tests_flat_map_read?(node)
                     accepted_required_tests_references.concat(
                       ripper_identifier_node_ids(node, "required_tests")
                     )
                   end
                 end
                 assert(assignments.length == 1,
                        "#{label} must contain exactly one required_tests assignment, found #{assignments.length}")
                 assert(seen_marker_writes.length == 1 &&
                        ripper_seen_marker_context?(*seen_marker_writes.first),
                        "#{label} must contain exactly one required_tests seen-marker write in the expected walk branch")
                 accepted_required_tests_references.concat(
                   ripper_identifier_node_ids(seen_marker_writes.first.fetch(0), "required_tests")
                 )
                 accepted_required_tests_references.concat(
                   ripper_identifier_node_ids(assignments.first.fetch(1), "required_tests")
                 )
                 escaped_references = required_tests_references.uniq - accepted_required_tests_references.uniq
                 assert(escaped_references.empty?,
                        "#{label} references required_tests outside an accepted declaration/read/write subtree")
                 unexpected_writes = writes.reject do |node|
                   node.equal?(assignments.first) || ripper_required_tests_seen_write?(node)
                 end
                 assert(unexpected_writes.empty? && unapproved_calls.empty?,
                        "#{label} writes required_tests outside its accepted declaration")
                 map = assignments.first.fetch(2)
                 ripper_hash_entries(map, label).flat_map do |suite, tests|
                   ripper_hash_entries(tests, "#{label} suite #{suite}").map do |test_name, seen|
                     false_literal = seen&.first == :var_ref && seen.dig(1, 0) == :@kw && seen.dig(1, 1) == "false"
                     assert(false_literal,
                            "#{label} test #{suite}/#{test_name} must initialize to false")
                     assert(suite.match?(/\A[A-Za-z_]\w*\z/) && test_name.match?(/\Atest[A-Za-z0-9_]+\(\)\z/),
                            "#{label} contains malformed required-test identity #{suite}/#{test_name}")
                     "#{suite}/#{test_name}"
                   end
                 end
               else
                 assert(false, "unsupported required-test registry format #{format.inspect}")
    end
  end

  with_g2a_failure_stage(:identity) do
    validate_required_test_identities(identities, label)
  end
end

def required_test_registry_difference(label, expected, actual)
  with_g2a_failure_stage(:identity) do
    validate_required_test_identities(expected, "#{label} expected registry")
    validate_required_test_identities(actual, "#{label} live registry")
  end
  missing = (expected.to_set - actual.to_set).to_a.sort
  extra = (actual.to_set - expected.to_set).to_a.sort
  return nil if missing.empty? && extra.empty?

  missing_text = missing.empty? ? "none" : missing.join(", ")
  extra_text = extra.empty? ? "none" : extra.join(", ")
  "#{label} expected/live #{expected.length}/#{actual.length}; missing: #{missing_text}; extra: #{extra_text}"
end

def assert_commented_registry_difference(difference, label)
  with_g2a_failure_stage(:comparison) do
    assert(!difference.nil?, "#{label} commented registry probe unexpectedly matched the required registry")
  end
  difference
end

def assert_ios_required_test_registry_mirrors
  unit_runner = File.join(ROOT, "Scripts/run-network-unit-tests.sh")
  coverage_runner = File.join(ROOT, "Scripts/run-network-coverage.sh")
  app_expected = IOS_APP_NETWORK_WIRING_REQUIRED_TESTS.map { |test| "NetworkWiringTests/#{test}" }
  differences = G2A_PROFILES.flat_map do |profile|
    package_live = nil
    unit_live = nil
    coverage_live = nil
    Dir.mktmpdir("g2a-live-registries") do |tmpdir|
      profile_label = profile.fetch(:name)
      profile_env = profile.fetch(:env)
      package_live = runtime_package_filters(
        unit_runner,
        tmpdir: tmpdir,
        label: "iOS package required-test registry [#{profile_label}]",
        env: profile_env
      )
      unit_function = runtime_shell_function(
        unit_runner,
        "assert_ios_app_xctest_executed",
        tmpdir: tmpdir,
        label: "iOS app unit required-test registry [#{profile_label}]",
        env: profile_env
      )
      unit_live = parse_required_test_registry(
        unit_function,
        format: :ruby_map,
        label: "iOS app unit required-test registry [#{profile_label}]"
      ).reject { |identity| identity.start_with?("RealBackendConfigurationTests/") }
      coverage_function = runtime_shell_function(
        coverage_runner,
        "assert_ios_app_coverage_xctest_executed",
        tmpdir: tmpdir,
        label: "iOS app coverage required-test registry [#{profile_label}]",
        env: profile_env
      )
      coverage_live = parse_required_test_registry(
        coverage_function,
        format: :ruby_map,
        label: "iOS app coverage required-test registry [#{profile_label}]"
      )
    end
    profile_label = profile.fetch(:name)
    [
      required_test_registry_difference("iOS package [#{profile_label}]", IOS_PACKAGE_REQUIRED_SWIFT_TEST_FILTERS, package_live),
      required_test_registry_difference("iOS app unit [#{profile_label}]", app_expected, unit_live),
      required_test_registry_difference("iOS app coverage [#{profile_label}]", app_expected, coverage_live)
    ].compact
  end
  assert(differences.empty?, differences.join("\n"))
end

def replace_registry_mutation_source_once(source, target, replacement, label)
  match_count = source.scan(Regexp.new(Regexp.escape(target))).length
  assert(match_count == 1, "#{label} expected exactly one source match, found #{match_count}")
  result = source.sub(target, replacement)
  assert(result != source, "#{label} did not change source")
  result
end

def mutate_required_test_registry(source, format:, mutation:, identities:)
  middle_identity = identities.fetch(identities.length / 2)
  suite, test_name = middle_identity.split("/", 2)
  first_test_name = identities.first.split("/", 2).fetch(1)

  case format
  when :ruby_map
    declaration = source.lines.find { |line| line.include?("\"#{test_name}\" => false") }
    assert(declaration, "missing app mutation declaration #{middle_identity}")
    case mutation
    when :missing_middle
      source.sub(declaration, "")
    when :extra
      source.sub(declaration, declaration.sub(test_name, "testSyntheticProbe()") + declaration)
    when :rename
      source.sub(declaration, declaration.sub(test_name, "#{test_name.delete_suffix("()")}Renamed()"))
    when :duplicate_display_name
      source.sub(
        /\n      \}\n\n      walk =/,
        ",\n        \"SyntheticRequiredTests\" => {\n          \"#{first_test_name}\" => false\n        }\n      }\n\n      walk ="
      )
    when :duplicate_suite_declaration
      source.sub(
        /\n      \}\n\n      walk =/,
        ",\n        \"#{suite}\" => {\n          \"testSyntheticSuiteDuplicate()\" => false\n        }\n      }\n\n      walk ="
      )
    when :symbol_key
      source.sub(declaration, declaration.sub("\"#{test_name}\"", ":\"#{test_name}\""))
    when :interpolated_key
      source.sub("\"#{suite}\" => {", "\"#{suite}\#{suffix}\" => {")
    when :commented_registry_before_live
      compact_entries = identities.group_by { |identity| identity.split("/", 2).fetch(0) }.map do |suite_name, suite_identities|
        tests = suite_identities.map do |identity|
          test = identity.split("/", 2).fetch(1)
          "\"#{test}\" => false"
        end.join(", ")
        "\"#{suite_name}\" => { #{tests} }"
      end.join(", ")
      source.sub(
        /      required_tests = \{.*?\n      \}\n\n      walk =/m,
        "      # required_tests = { #{compact_entries} }\n      required_tests = {}\n\n      walk ="
      )
    when :missing_assignment
      source.sub("required_tests =", "ignored_required_tests =")
    when :multiple_assignments
      source.sub("\n\n      walk =", "\n      required_tests = {}\n\n      walk =")
    when :post_literal_mutation
      source.sub(
        "\n\n      walk =",
        "\n      required_tests[\"#{suite}\"][\"testSyntheticPostLiteral()\"] = false\n\n      walk ="
      )
    when :alias_escape
      source.sub(
        "\n\n      walk =",
        "\n      registry_alias = required_tests\n" \
          "      registry_alias[\"#{suite}\"][\"testSyntheticAliasMutation()\"] = false\n\n      walk ="
      )
    when :moved_seen_marker
      live_seen_markers = source.lines.select do |line|
        line.strip == 'required_tests.fetch(current_suite)[node["name"]] = true'
      end
      assert(live_seen_markers.length == 1,
             "moved seen-marker mutation expected exactly one live marker, found #{live_seen_markers.length}")
      source_without_marker = replace_registry_mutation_source_once(
        source,
        live_seen_markers.first,
        "",
        "moved seen-marker removal"
      )
      replace_registry_mutation_source_once(
        source_without_marker,
        "\n\n      walk =",
        "\n      node = { \"name\" => \"#{first_test_name}\" }\n" \
          "      current_suite = \"#{suite}\"\n" \
          "      required_tests.fetch(current_suite)[node[\"name\"]] = true\n\n      walk =",
        "moved seen-marker insertion"
      )
    when :class_substitution
      source.sub("\"#{suite}\" => {", "\"SyntheticRequiredTests\" => {")
    when :malformed_token
      source.sub(declaration, declaration.sub(test_name, "malformed token"))
    when :duplicate_declaration
      source.sub(declaration, declaration * 2)
    when :unterminated_map
      source.sub(/\n      \}\n\n      walk =/, "\n\n      walk =")
    else
      assert(false, "unsupported required-test registry mutation #{mutation.inspect}")
    end
  else
    assert(false, "unsupported required-test registry format #{format.inspect}")
  end
end

def expected_required_test_registry_mutation_difference(format:, mutation:, identities:)
  middle_identity = identities.fetch(identities.length / 2)
  suite, test_name = middle_identity.split("/", 2)
  case mutation
  when :missing_middle
    [[middle_identity], []]
  when :extra
    extra = format == :package ? "SyntheticRequiredTests/testSyntheticProbe" : "#{suite}/testSyntheticProbe()"
    [[], [extra]]
  when :rename
    renamed_test = format == :package ? "#{test_name}Renamed" : "#{test_name.delete_suffix("()")}Renamed()"
    [[middle_identity], ["#{suite}/#{renamed_test}"]]
  when :class_substitution
    moved = format == :package ? [middle_identity] : identities.select { |identity| identity.start_with?("#{suite}/") }
    [moved, moved.map { |identity| identity.sub(/\A[^\/]+/, "SyntheticRequiredTests") }]
  else
    assert(false, "unsupported comparison mutation #{mutation.inspect}")
  end
end

def mutate_required_test_identities(identities, mutation)
  mutated = identities.dup
  middle_index = mutated.length / 2
  suite, test_name = mutated.fetch(middle_index).split("/", 2)
  case mutation
  when :missing_middle
    mutated.delete_at(middle_index)
  when :extra
    mutated << "SyntheticRequiredTests/testSyntheticProbe"
  when :rename
    mutated[middle_index] = "#{suite}/#{test_name}Renamed"
  when :class_substitution
    mutated[middle_index] = "SyntheticRequiredTests/#{test_name}"
  when :malformed_token
    mutated[middle_index] = "malformed token"
  when :duplicate_display_name
    mutated << "SyntheticRequiredTests/#{mutated.first.split("/", 2).fetch(1)}"
  when :duplicate_declaration
    mutated.insert(middle_index, mutated.fetch(middle_index))
  when :reorder
    mutated.reverse!
  else
    assert(false, "unsupported required-test identity mutation #{mutation.inspect}")
  end
  mutated
end

def g2a_package_filter_override(identities)
  <<~BASH
    ios_package_required_swift_test_filters() {
      cat <<'EOF'
    #{identities.join("\n")}
    EOF
    }
  BASH
end

def assert_required_test_registry_mutation_behavior
  unit_body = script("Scripts/run-network-unit-tests.sh")
  coverage_body = script("Scripts/run-network-coverage.sh")
  runtime_controls = {
    "escaped_newline" => {
      override: <<~'BASH',
        ios_package_required_swift_test_filters() \
        {
          printf '%s\n' 'SyntheticRequiredTests/testEscapedNewlineBinding'
        }
      BASH
      expected: ["SyntheticRequiredTests/testEscapedNewlineBinding"]
    },
    "alternate_syntax" => {
      override: <<~'BASH',
        function ios_package_required_swift_test_filters {
          printf '%s\n' 'SyntheticRequiredTests/testAlternateSyntaxBinding'
        }
      BASH
      expected: ["SyntheticRequiredTests/testAlternateSyntaxBinding"]
    },
    "heredoc_text" => {
      override: <<~'BASH',
        g2a_function_text_control() {
          cat <<'EOF' >/dev/null
        function ios_package_required_swift_test_filters {
        EOF
        }
      BASH
      expected: IOS_PACKAGE_REQUIRED_SWIFT_TEST_FILTERS
    },
    "ci_conditional" => {
      override: <<~'BASH',
        if [[ "${GITHUB_ACTIONS:-}" == "true" ]]; then
          ios_package_required_swift_test_filters() {
            printf '%s\n' 'SyntheticRequiredTests/testCIConditionalBinding'
          }
        fi
      BASH
      expected: IOS_PACKAGE_REQUIRED_SWIFT_TEST_FILTERS,
      expected_by_profile: {
        "GitHub Actions CI" => ["SyntheticRequiredTests/testCIConditionalBinding"]
      }
    }
  }
  G2A_PROFILES.each do |profile|
    profile_name = profile.fetch(:name)
    profile_env = profile.fetch(:env)
  runtime_controls.each do |name, control|
    Dir.mktmpdir("g2a-runtime-control") do |tmpdir|
      runner = write_g2a_runner_fixture(
        unit_body,
        runner_name: "run-network-unit-tests.sh",
        override: control.fetch(:override),
        tmpdir: tmpdir,
        label: "#{name} runtime binding control [#{profile_name}]"
      )
      expected = control.fetch(:expected_by_profile, {}).fetch(profile_name, control.fetch(:expected))
      runtime_identities = runtime_package_filters(
        runner,
        tmpdir: tmpdir,
        label: "#{name} runtime binding control [#{profile_name}]",
        env: profile_env
      )
      assert(runtime_identities == expected,
             "#{name} runtime binding control [#{profile_name}] produced #{runtime_identities.inspect}")
      effective_function = runtime_shell_function(
        runner,
        "ios_package_required_swift_test_filters",
        tmpdir: tmpdir,
        label: "#{name} runtime binding control [#{profile_name}]",
        env: profile_env
      )
      expected.each do |identity|
        assert(effective_function.include?(identity),
               "#{name} effective function [#{profile_name}] omitted runtime identity #{identity}")
      end
    end
  end
  app_expected = IOS_APP_NETWORK_WIRING_REQUIRED_TESTS.map { |test| "NetworkWiringTests/#{test}" }
  unit_runner = File.join(ROOT, "Scripts/run-network-unit-tests.sh")
  coverage_runner = File.join(ROOT, "Scripts/run-network-coverage.sh")
  unit_guard = nil
  coverage_guard = nil
  Dir.mktmpdir("g2a-effective-app-guards") do |tmpdir|
    unit_guard = runtime_shell_function(
      unit_runner,
      "assert_ios_app_xctest_executed",
      tmpdir: tmpdir,
      label: "iOS app unit mutation baseline [#{profile_name}]",
      env: profile_env
    )
    coverage_guard = runtime_shell_function(
      coverage_runner,
      "assert_ios_app_coverage_xctest_executed",
      tmpdir: tmpdir,
      label: "iOS app coverage mutation baseline [#{profile_name}]",
      env: profile_env
    )
  end
  registries = [
    {
      label: "iOS app unit [#{profile_name}]",
      format: :ruby_map,
      source: unit_guard,
      runner_source: unit_body,
      runner_name: "run-network-unit-tests.sh",
      function_name: "assert_ios_app_xctest_executed",
      expected: app_expected + IOS_APP_REAL_BACKEND_CONFIGURATION_REQUIRED_TESTS.map do |test|
        "RealBackendConfigurationTests/#{test}"
      end
    },
    {
      label: "iOS app coverage [#{profile_name}]",
      format: :ruby_map,
      source: coverage_guard,
      runner_source: coverage_body,
      runner_name: "run-network-coverage.sh",
      function_name: "assert_ios_app_coverage_xctest_executed",
      expected: app_expected
    }
  ]

  %i[missing_middle extra rename class_substitution].each do |mutation|
    package_label = "iOS package [#{profile_name}]"
    mutated_identities = mutate_required_test_identities(IOS_PACKAGE_REQUIRED_SWIFT_TEST_FILTERS, mutation)
    Dir.mktmpdir("g2a-package-registry-mutation") do |tmpdir|
      fixture = write_g2a_runner_fixture(
        unit_body,
        runner_name: "run-network-unit-tests.sh",
        override: g2a_package_filter_override(mutated_identities),
        tmpdir: tmpdir,
        label: "#{package_label} #{mutation} mutation"
      )
      actual = runtime_package_filters(
        fixture,
        tmpdir: tmpdir,
        label: "#{package_label} #{mutation} mutation",
        env: profile_env
      )
      difference = required_test_registry_difference(package_label, IOS_PACKAGE_REQUIRED_SWIFT_TEST_FILTERS, actual)
      missing, extra = expected_required_test_registry_mutation_difference(
        format: :package,
        mutation: mutation,
        identities: IOS_PACKAGE_REQUIRED_SWIFT_TEST_FILTERS
      )
      missing_text = missing.empty? ? "none" : missing.sort.join(", ")
      extra_text = extra.empty? ? "none" : extra.sort.join(", ")
      expected_difference = "#{package_label} expected/live #{IOS_PACKAGE_REQUIRED_SWIFT_TEST_FILTERS.length}/#{actual.length}; " \
        "missing: #{missing_text}; extra: #{extra_text}"
      with_g2a_failure_stage(:comparison) do
        assert(difference == expected_difference,
               "#{package_label} #{mutation} runtime mutation reported #{difference.inspect}")
      end
    end
  end
  %i[malformed_token duplicate_display_name duplicate_declaration].each do |mutation|
    package_label = "iOS package [#{profile_name}]"
    mutated_identities = mutate_required_test_identities(IOS_PACKAGE_REQUIRED_SWIFT_TEST_FILTERS, mutation)
    expected_message = case mutation
                       when :malformed_token
                         "#{package_label} #{mutation} mutation contains malformed required-test identity \"malformed token\""
                       when :duplicate_display_name
                         test_name = IOS_PACKAGE_REQUIRED_SWIFT_TEST_FILTERS.first.split("/", 2).fetch(1)
                         "#{package_label} #{mutation} mutation contains duplicate required-test display name #{test_name}"
                       when :duplicate_declaration
                         identity = IOS_PACKAGE_REQUIRED_SWIFT_TEST_FILTERS.fetch(
                           IOS_PACKAGE_REQUIRED_SWIFT_TEST_FILTERS.length / 2
                         )
                         "#{package_label} #{mutation} mutation contains duplicate required-test identity #{identity}"
                       end
    assert_g2a_failure(
      :identity,
      "#{package_label} #{mutation} mutation",
      expected_message: expected_message
    ) do
      Dir.mktmpdir("g2a-package-invalid-mutation") do |tmpdir|
        fixture = write_g2a_runner_fixture(
          unit_body,
          runner_name: "run-network-unit-tests.sh",
          override: g2a_package_filter_override(mutated_identities),
          tmpdir: tmpdir,
          label: "#{package_label} #{mutation} mutation"
        )
        runtime_package_filters(
          fixture,
          tmpdir: tmpdir,
          label: "#{package_label} #{mutation} mutation",
          env: profile_env
        )
      end
    end
  end
  wrong_stage_failure = capture_g2a_failure do
    Dir.mktmpdir("g2a-wrong-stage-control") do |tmpdir|
      write_g2a_runner_fixture(
        unit_body,
        runner_name: "run-network-unit-tests.sh",
        override: "#{g2a_package_filter_override(["malformed token"])}\nif true; then",
        tmpdir: tmpdir,
        label: "iOS package [#{profile_name}] wrong-stage masking control"
      )
    end
  end
  assert(wrong_stage_failure&.stage == :syntax,
         "iOS package [#{profile_name}] wrong-stage control did not fail at syntax: " \
           "#{wrong_stage_failure&.stage.inspect}")
  assert(wrong_stage_failure.stage != :identity,
         "iOS package [#{profile_name}] wrong-stage syntax failure satisfied an identity rejection")
  unterminated_heredoc = replace_registry_mutation_source_once(
    g2a_package_filter_override(IOS_PACKAGE_REQUIRED_SWIFT_TEST_FILTERS),
    "\nEOF\n",
    "\n",
    "iOS package [#{profile_name}] unterminated heredoc mutation"
  )
  assert_g2a_failure(:syntax, "iOS package [#{profile_name}] unterminated heredoc mutation") do
    Dir.mktmpdir("g2a-package-unterminated-heredoc") do |tmpdir|
      write_g2a_runner_fixture(
        unit_body,
        runner_name: "run-network-unit-tests.sh",
        override: unterminated_heredoc,
        tmpdir: tmpdir,
        label: "iOS package [#{profile_name}] unterminated heredoc mutation"
      )
    end
  end
  Dir.mktmpdir("g2a-package-reorder-control") do |tmpdir|
    reordered = mutate_required_test_identities(IOS_PACKAGE_REQUIRED_SWIFT_TEST_FILTERS, :reorder)
    fixture = write_g2a_runner_fixture(
      unit_body,
      runner_name: "run-network-unit-tests.sh",
      override: g2a_package_filter_override(reordered),
      tmpdir: tmpdir,
      label: "iOS package reorder control [#{profile_name}]"
    )
    actual = runtime_package_filters(
      fixture,
      tmpdir: tmpdir,
      label: "iOS package reorder control [#{profile_name}]",
      env: profile_env
    )
    assert(required_test_registry_difference("iOS package [#{profile_name}]", IOS_PACKAGE_REQUIRED_SWIFT_TEST_FILTERS, actual).nil?,
           "iOS package reorder control [#{profile_name}] changed the exact set")
  end

  [
    [unit_body, "run-network-unit-tests.sh", "phase_ios_package_tests", "assert_ios_package_swift_tests_executed"],
    [unit_body, "run-network-unit-tests.sh", "phase_ios_app_network_wiring_tests", "assert_ios_app_xctest_executed"],
    [coverage_body, "run-network-coverage.sh", "phase_ios_app_coverage", "assert_ios_app_coverage_xctest_executed"]
  ].each do |runner_source, runner_name, phase_name, guard_name|
    override = <<~BASH
      #{phase_name}() {
        :
      }
    BASH
    Dir.mktmpdir("g2a-phase-override") do |tmpdir|
      fixture = write_g2a_runner_fixture(
        runner_source,
        runner_name: runner_name,
        override: override,
        tmpdir: tmpdir,
        label: "#{phase_name} runtime override [#{profile_name}]"
      )
      effective_phase = runtime_shell_function(
        fixture,
        phase_name,
        tmpdir: tmpdir,
        label: "#{phase_name} runtime override [#{profile_name}]",
        env: profile_env
      )
      assert(!effective_phase.include?(guard_name),
             "#{phase_name} runtime override unexpectedly retained #{guard_name}")
      _stdout, stderr, status = run_g2a_phase(
        fixture,
        phase_name,
        tmpdir: tmpdir,
        env: profile_env
      )
      assert(status.success?, "#{phase_name} runtime no-op override failed: #{stderr}")
    end
  end

  registries.select { |registry| registry.fetch(:format) == :ruby_map }.each do |registry|
    identities = parse_required_test_registry(
      registry.fetch(:source),
      format: registry.fetch(:format),
      label: registry.fetch(:label)
    )
    separator_control = registry.fetch(:source).sub(
      "\n\n      walk =",
      "\n      \n      walk ="
    )
    assert(separator_control != registry.fetch(:source),
           "#{registry.fetch(:label)} separator control did not change source")
    control_identities = nil
    Dir.mktmpdir("g2a-app-separator-control") do |tmpdir|
      control_identities = runtime_app_registry_from_override(
        registry,
        separator_control,
        tmpdir: tmpdir,
        label: "#{registry.fetch(:label)} separator-format control",
        env: profile_env
      )
    end
    assert(control_identities == identities,
           "#{registry.fetch(:label)} separator-format control changed parsed identities")
    assert_g2a_failure(
      :construction,
      "#{registry.fetch(:label)} moved seen-marker construction control"
    ) do
      with_g2a_failure_stage(:construction) do
        mutate_required_test_registry(
          separator_control,
          format: registry.fetch(:format),
          mutation: :moved_seen_marker,
          identities: identities
        )
      end
    end
  end

  comparison_mutations = %i[missing_middle extra rename class_substitution]
  base_parser_mutations = %i[duplicate_display_name malformed_token duplicate_declaration unterminated_map]
  registries.select { |registry| registry.fetch(:format) == :ruby_map }.each do |registry|
    identities = parse_required_test_registry(
      registry.fetch(:source),
      format: registry.fetch(:format),
      label: registry.fetch(:label)
    )
    commented = mutate_required_test_registry(
      registry.fetch(:source),
      format: registry.fetch(:format),
      mutation: :commented_registry_before_live,
      identities: identities
    )
    commented_actual = nil
    Dir.mktmpdir("g2a-app-commented-registry") do |tmpdir|
      commented_actual = runtime_app_registry_from_override(
        registry,
        commented,
        tmpdir: tmpdir,
        label: "#{registry.fetch(:label)} commented registry probe",
        env: profile_env
      )
    end
    commented_difference = required_test_registry_difference(
      registry.fetch(:label),
      registry.fetch(:expected),
      commented_actual
    )
    assert_commented_registry_difference(commented_difference, registry.fetch(:label))
    if profile_name == "clean local" && registry.fetch(:label).start_with?("iOS app unit")
      fault_label = "#{registry.fetch(:label)} commented registry fault injection"
      assert_g2a_failure(
        :comparison,
        fault_label,
        expected_message: "#{registry.fetch(:label)} commented registry probe unexpectedly matched the required registry"
      ) do
        assert_commented_registry_difference(nil, registry.fetch(:label))
      end
    end
    %i[missing_assignment multiple_assignments].each do |mutation|
      mutated = mutate_required_test_registry(
        registry.fetch(:source),
        format: registry.fetch(:format),
        mutation: mutation,
        identities: identities
      )
      assert_g2a_failure(:parser, "#{registry.fetch(:label)} #{mutation} probe") do
        Dir.mktmpdir("g2a-app-assignment-mutation") do |tmpdir|
          runtime_app_registry_from_override(
            registry,
            mutated,
            tmpdir: tmpdir,
            label: "#{registry.fetch(:label)} #{mutation} probe",
            env: profile_env
          )
        end
      end
    end
  end

  registries.each do |registry|
    identities = parse_required_test_registry(
      registry.fetch(:source),
      format: registry.fetch(:format),
      label: registry.fetch(:label)
    )
    comparison_mutations.each do |mutation|
      mutated = mutate_required_test_registry(
        registry.fetch(:source),
        format: registry.fetch(:format),
        mutation: mutation,
        identities: identities
      )
      actual = nil
      Dir.mktmpdir("g2a-app-comparison-mutation") do |tmpdir|
        actual = runtime_app_registry_from_override(
          registry,
          mutated,
          tmpdir: tmpdir,
          label: "#{registry.fetch(:label)} #{mutation} probe",
          env: profile_env
        )
      end
      difference = required_test_registry_difference(registry.fetch(:label), registry.fetch(:expected), actual)
      missing, extra = expected_required_test_registry_mutation_difference(
        format: registry.fetch(:format),
        mutation: mutation,
        identities: identities
      )
      missing_text = missing.empty? ? "none" : missing.sort.join(", ")
      extra_text = extra.empty? ? "none" : extra.sort.join(", ")
      expected_difference = "#{registry.fetch(:label)} expected/live #{registry.fetch(:expected).length}/#{actual.length}; " \
        "missing: #{missing_text}; extra: #{extra_text}"
      with_g2a_failure_stage(:comparison) do
        assert(difference == expected_difference,
               "#{registry.fetch(:label)} #{mutation} mutation reported #{difference.inspect}")
      end
    end
    parser_mutations = base_parser_mutations + %i[
      duplicate_suite_declaration
      symbol_key
      interpolated_key
      post_literal_mutation
      alias_escape
      moved_seen_marker
    ]
    parser_mutations.each do |mutation|
      mutated = mutate_required_test_registry(
        registry.fetch(:source),
        format: registry.fetch(:format),
        mutation: mutation,
        identities: identities
      )
      expected_stage = mutation == :duplicate_display_name ? :identity : :parser
      probe_label = "#{registry.fetch(:label)} #{mutation} probe"
      middle_identity = identities.fetch(identities.length / 2)
      suite, test_name = middle_identity.split("/", 2)
      expected_message = case mutation
                         when :duplicate_display_name
                           first_test = identities.first.split("/", 2).fetch(1)
                           "#{probe_label} contains duplicate required-test display name #{first_test}"
                         when :malformed_token
                           "#{probe_label} contains malformed required-test identity #{suite}/malformed token"
                         when :duplicate_declaration
                           "#{probe_label} suite #{suite} contains duplicate key #{test_name}"
                         when :unterminated_map
                           "#{probe_label} contains malformed embedded Ruby"
                         end
      assert_g2a_failure(
        expected_stage,
        probe_label,
        expected_message: expected_message
      ) do
        Dir.mktmpdir("g2a-app-parser-mutation") do |tmpdir|
          runtime_app_registry_from_override(
            registry,
            mutated,
            tmpdir: tmpdir,
            label: "#{registry.fetch(:label)} #{mutation} probe",
            env: profile_env
          )
        end
      end
    end
  end
  end

  duplicate_expected = IOS_PACKAGE_REQUIRED_SWIFT_TEST_FILTERS.dup
  duplicate_expected.insert(1, duplicate_expected.first)
  assert_g2a_failure(:identity, "iOS package duplicate expected probe") do
    required_test_registry_difference(
      "iOS package duplicate expected probe",
      duplicate_expected,
      IOS_PACKAGE_REQUIRED_SWIFT_TEST_FILTERS
    )
  end
end

def assert_redaction_behavior(path)
  sentinel = "codex-redaction-sentinel-#{Process.pid}"
  base_url_sentinel = "https://codex-redaction-url-sentinel-#{Process.pid}.example.test/private?token=secret"
  file_sentinel = "/tmp/codex-redaction-file-sentinel-#{Process.pid}.txt"
  device_sentinel = "emulator-#{Process.pid}"
  simulator_sentinel = "00000000-0000-0000-0000-#{Process.pid.to_s.rjust(12, "0")[-12, 12]}"
  path_sentinel = "/tmp/codex-redaction-path-sentinel-#{Process.pid}"
  bearer_sentinel = "Bearer codexBearerSecret.#{Process.pid}.token"
  email_sentinel = "mavio-redaction-#{Process.pid}@example.com"
  body = script(path)
  functions = [
    "redact_sensitive_text",
    "redact_stream"
  ].each_with_object([]) do |name, selected|
    selected << extract_shell_function(body, name) if body.include?("#{name}()")
  end

  Tempfile.create(["redaction-validation", ".sh"]) do |file|
    file.write(<<~BASH)
      #!/usr/bin/env bash
      set -euo pipefail
      VERIFICATION_CODE="#{sentinel}"
      BASE_URL="#{base_url_sentinel}"
      VERIFICATION_CODE_FILE="#{file_sentinel}"
      SIMULATOR_VERIFICATION_CODE_FILE="#{file_sentinel}.sim"
      ANDROID_SERIAL="#{device_sentinel}"
      MAVIO_ANDROID_DEVICE_ID="#{device_sentinel}-configured"
      simulator_id="#{simulator_sentinel}"
      PROJECT="#{path_sentinel}/Mavio.xcodeproj"
      repo_root="#{path_sentinel}"
      IOS_REPO="#{path_sentinel}/ios"
      ANDROID_REPO="#{path_sentinel}/android"
      ANDROID_HOME_RESOLVED="#{path_sentinel}/sdk"
      ADB="#{path_sentinel}/sdk/platform-tools/adb"
      EMULATOR="#{path_sentinel}/sdk/emulator/emulator"
      LOG_DIR="#{path_sentinel}/logs"
      #{functions.join("\n\n")}
      printf '%s\\n' 'token=#{sentinel} MAVIO_TEST_VERIFICATION_CODE=#{sentinel} MAVIO_REAL_BACKEND_VERIFICATION_CODE=#{sentinel} mavioVerificationCode=#{sentinel} mavioVerificationCodeFile=#{file_sentinel}.android mavioRealBackendVerificationCodeFile=#{file_sentinel}.real -PmavioVerificationCodeFile=#{file_sentinel}.gradle MAVIO_TEST_VERIFICATION_CODE_FILE=#{file_sentinel} SIMCTL_CHILD_MAVIO_TEST_VERIFICATION_CODE_FILE=#{file_sentinel}.sim MAVIO_TEST_BASE_URL=#{base_url_sentinel} MAVIO_REAL_BACKEND_BASE_URL=#{base_url_sentinel} destination id=#{simulator_sentinel} serial #{device_sentinel} path #{path_sentinel}/ios Authorization: #{bearer_sentinel} email=#{email_sentinel}' | redact_stream
    BASH
    file.close

    stdout, stderr, status = Open3.capture3("bash", file.path)
    assert(status.success?, "#{path} redact_stream behavioral probe failed: #{stderr}")
    assert(!stdout.include?(sentinel), "#{path} redact_stream leaked the verification-code sentinel")
    assert(!stdout.include?(base_url_sentinel), "#{path} redact_stream leaked the base-url sentinel")
    assert(!stdout.include?(file_sentinel), "#{path} redact_stream leaked the verification-code file sentinel")
    assert(!stdout.include?(device_sentinel), "#{path} redact_stream leaked the Android device sentinel")
    assert(!stdout.include?(simulator_sentinel), "#{path} redact_stream leaked the simulator sentinel")
    assert(!stdout.include?(path_sentinel), "#{path} redact_stream leaked the path sentinel")
    assert(!stdout.include?(bearer_sentinel), "#{path} redact_stream leaked the bearer-token sentinel")
    assert(!stdout.include?(email_sentinel), "#{path} redact_stream leaked the email sentinel")
    assert(stdout.include?("<redacted>"), "#{path} redact_stream did not emit redacted markers")
    assert(stdout.include?("<redacted-url>"), "#{path} redact_stream did not emit redacted-url markers")
    assert(stdout.include?("<redacted-file>"), "#{path} redact_stream did not emit redacted-file markers")
    assert(stdout.include?("<redacted-device>"), "#{path} redact_stream did not emit redacted-device markers")
    assert(stdout.include?("<redacted-path>"), "#{path} redact_stream did not emit redacted-path markers")
    assert(stdout.include?("<redacted-email>"), "#{path} redact_stream did not emit redacted-email markers")
    assert(!stdout.include?("MAVIO_TEST_VERIFICATION_CODE=#{sentinel}"),
           "#{path} redact_stream leaked MAVIO_TEST_VERIFICATION_CODE assignment")
  end
end

def assert_verification_code_file_reader_behavior(path)
  function = extract_shell_function(script(path), "read_verification_code_file")

  Tempfile.create(["verification-code-good", ".txt"]) do |good|
    Tempfile.create(["verification-code-embedded-newline", ".txt"]) do |embedded_newline|
      Tempfile.create(["verification-code-leading-newline", ".txt"]) do |leading_newline|
        Tempfile.create(["verification-code-crlf", ".txt"]) do |crlf|
          good.write("123456\n")
          good.close
          embedded_newline.write("123456\n789")
          embedded_newline.close
          leading_newline.write("\n123456")
          leading_newline.close
          crlf.write("123456\r\n")
          crlf.close

          Tempfile.create(["verification-code-reader-validation", ".sh"]) do |file|
            file.write(<<~BASH)
              #!/usr/bin/env bash
              set -euo pipefail
              MAX_VERIFICATION_CODE_FILE_BYTES=64
              #{function}

              good="$(read_verification_code_file "$1")"
              [[ "$good" == "123456" ]]

              if read_verification_code_file "$2" >"$5.out" 2>"$5.err"; then
                exit 11
              fi
              if grep -Fq "$2" "$5.err" || grep -Fq "123456" "$5.err" || grep -Fq "789" "$5.err"; then
                exit 12
              fi

              if read_verification_code_file "$3" >"$5.out" 2>"$5.err"; then
                exit 13
              fi
              if grep -Fq "$3" "$5.err" || grep -Fq "123456" "$5.err"; then
                exit 14
              fi

              if read_verification_code_file "$4" >"$5.out" 2>"$5.err"; then
                exit 15
              fi
              if grep -Fq "$4" "$5.err" || grep -Fq "123456" "$5.err"; then
                exit 16
              fi
            BASH
            file.close

            marker = "#{file.path}.marker"
            _stdout, stderr, status = Open3.capture3(
              "bash",
              file.path,
              good.path,
              embedded_newline.path,
              leading_newline.path,
              crlf.path,
              marker
            )
            assert(status.success?, "#{path} verification-code file reader behavioral probe failed: #{stderr}")
          end
        end
      end
    end
  end
end

def assert_timeout_command_redaction_behavior(path)
  sentinel = "codex-timeout-redaction-sentinel-#{Process.pid}"
  base_url_sentinel = "https://codex-timeout-url-sentinel-#{Process.pid}.example.test/private?token=secret"
  file_sentinel = "/tmp/codex-timeout-file-sentinel-#{Process.pid}.txt"
  device_sentinel = "emulator-#{Process.pid}"
  body = script(path)
  functions = [
    "redact_sensitive_text",
    "redact_command_argument",
    "quote_command",
    "redact_stream",
    "cleanup_timeout_temp_files",
    "terminate_timed_out_process",
    "run_with_timeout"
  ].each_with_object([]) do |name, selected|
    selected << extract_shell_function(body, name) if body.include?("#{name}()")
  end

  Tempfile.create(["timeout-redaction-validation", ".sh"]) do |file|
    file.write(<<~BASH)
      #!/usr/bin/env bash
      set -euo pipefail
      VERIFICATION_CODE="#{sentinel}"
      BASE_URL="#{base_url_sentinel}"
      VERIFICATION_CODE_FILE="#{file_sentinel}"
      ANDROID_SERIAL="#{device_sentinel}"
      TERMINATION_GRACE_SECONDS=1
      PHASE_CLEANUP_GRACE_SECONDS=1
      #{functions.join("\n\n")}
      set +e
      run_with_timeout 1 env MAVIO_TEST_VERIFICATION_CODE="#{sentinel}" MAVIO_TEST_VERIFICATION_CODE_FILE="#{file_sentinel}" MAVIO_REAL_BACKEND_VERIFICATION_CODE="#{sentinel}" MAVIO_REAL_BACKEND_BASE_URL="#{base_url_sentinel}" mavioVerificationCodeFile="#{file_sentinel}.android" mavioRealBackendVerificationCodeFile="#{file_sentinel}.real" -PmavioVerificationCodeFile="#{file_sentinel}.gradle" bash -c 'sleep 3' -- "#{device_sentinel}"
      status="$?"
      set -e
      if [[ "$status" -ne 124 ]]; then
        printf 'expected timeout status 124, got %s\\n' "$status" >&2
        exit 1
      fi
    BASH
    file.close

    stdout, stderr, status = Open3.capture3("bash", file.path)
    assert(status.success?, "#{path} timeout redaction probe failed: #{stderr}")
    combined = "#{stdout}\n#{stderr}"
    assert(!combined.include?(sentinel), "#{path} timeout command rendering leaked the verification-code sentinel")
    assert(!combined.include?(base_url_sentinel), "#{path} timeout command rendering leaked the base-url sentinel")
    assert(!combined.include?(file_sentinel), "#{path} timeout command rendering leaked the verification-code file sentinel")
    assert(!combined.include?(device_sentinel), "#{path} timeout command rendering leaked the device sentinel")
    assert(combined.include?("MAVIO_TEST_VERIFICATION_CODE=") && combined.include?("redacted"),
           "#{path} timeout command rendering did not redact MAVIO_TEST_VERIFICATION_CODE")
    assert(combined.include?("MAVIO_TEST_VERIFICATION_CODE_FILE=") && combined.include?("redacted-file"),
           "#{path} timeout command rendering did not redact MAVIO_TEST_VERIFICATION_CODE_FILE")
    assert(combined.include?("MAVIO_REAL_BACKEND_BASE_URL=") && combined.include?("redacted-url"),
           "#{path} timeout command rendering did not redact MAVIO_REAL_BACKEND_BASE_URL")
  end
end

def assert_real_backend_xctest_guard_behavior
  body = script("Scripts/run-real-backend-tests.sh")
  function = extract_shell_function(body, "assert_real_backend_xctest_executed")
  json_function = extract_shell_function(body, "assert_real_backend_xctest_results_json")

  assert(body.include?("-resultBundlePath"),
         "run-real-backend-tests.sh must write an xcresult bundle")
  assert(function.include?("xcrun xcresulttool get test-results tests"),
         "run-real-backend-tests.sh real backend guard must parse structured xcresult test results")
  assert(!function.include?("grep"),
         "run-real-backend-tests.sh real backend guard must not prove execution with log grep")

  required_tests = {
    "RealBackendLifecycleTests" => "testEmailRegistrationSessionProfileCreditsRefreshAndDeleteLifecycle()",
    "RealBackendAutoRefreshTests" => "testProactiveRefreshFreshTokenSingleFlightAndReuse()",
    "RealBackendForcedLogoutReloginTests" => "testInvalidatedSessionsForceLogoutAndCanRelogin()",
    "RealBackendSessionUITests" => "testBackendInvalidationReturnsToLoginAndAuthenticationFlowRecovers()"
  }
  passed_json = {
    "testNodes" => required_tests.map do |suite, test|
      {
        "nodeType" => "Test Suite",
        "name" => suite,
        "result" => "Passed",
        "children" => [
          {
            "nodeType" => "Test Case",
            "name" => test,
            "result" => "Passed",
            "children" => []
          }
        ]
      }
    end
  }
  skipped_json = {
    "testNodes" => [
      {
        "nodeType" => "Test Suite",
        "name" => "RealBackendLifecycleTests",
        "result" => "Skipped",
        "children" => [
          {
            "nodeType" => "Test Case",
            "name" => "testEmailRegistrationSessionProfileCreditsRefreshAndDeleteLifecycle()",
            "result" => "Skipped",
            "children" => []
          }
        ]
      }
    ]
  }
  missing_json = { "testNodes" => [] }
  partial_json = {
    "testNodes" => passed_json.fetch("testNodes").reject do |node|
      node.fetch("name") == "RealBackendSessionUITests"
    end
  }
  extended_json = Marshal.load(Marshal.dump(passed_json))
  extended_ui_suite = extended_json.fetch("testNodes").find do |node|
    node.fetch("name") == "RealBackendSessionUITests"
  end
  extended_ui_suite.fetch("children") << {
    "nodeType" => "Test Case",
    "name" => "testExtendedRegistrationLoginAndPasswordResetFlows()",
    "result" => "Passed",
    "children" => []
  }

  Tempfile.create(["xctest-guard-passed", ".json"]) do |passed|
    passed.write(JSON.generate(passed_json))
    passed.close
    Tempfile.create(["xctest-guard-skipped", ".json"]) do |skipped|
      skipped.write(JSON.generate(skipped_json))
      skipped.close
      Tempfile.create(["xctest-guard-missing", ".json"]) do |missing|
        missing.write(JSON.generate(missing_json))
        missing.close
        Tempfile.create(["xctest-guard-partial", ".json"]) do |partial|
          partial.write(JSON.generate(partial_json))
          partial.close
          Tempfile.create(["xctest-guard-validation", ".sh"]) do |file|
            file.write(<<~BASH)
            #!/usr/bin/env bash
            set -euo pipefail
            #{json_function}
            #{function}
            assert_real_backend_xctest_results_json <"#{passed.path}"
            if assert_real_backend_xctest_results_json <"#{skipped.path}" >/dev/null 2>&1; then
              printf 'skipped real-backend XCTest result was accepted\\n' >&2
              exit 1
            fi
            if assert_real_backend_xctest_results_json <"#{missing.path}" >/dev/null 2>&1; then
              printf 'missing real-backend XCTest result was accepted\\n' >&2
              exit 1
            fi
            if assert_real_backend_xctest_results_json <"#{partial.path}" >/dev/null 2>&1; then
              printf 'partial real-backend XCTest result was accepted\\n' >&2
              exit 1
            fi
          BASH
            file.close

            stdout, stderr, status = Open3.capture3("bash", file.path)
            assert(status.success?, "run-real-backend-tests.sh XCTest execution guard probe failed: #{stdout}\n#{stderr}")
          end
        end
      end
    end
  end

  Tempfile.create(["xctest-guard-extended", ".json"]) do |extended|
    extended.write(JSON.generate(extended_json))
    extended.close
    Tempfile.create(["xctest-guard-core-only", ".json"]) do |core_only|
      core_only.write(JSON.generate(passed_json))
      core_only.close
      Tempfile.create(["xctest-guard-extended-validation", ".sh"]) do |file|
        file.write(<<~BASH)
          #!/usr/bin/env bash
          set -euo pipefail
          #{json_function}
          MAVIO_RUN_REAL_BACKEND_EXTENDED_TESTS=1 \
            assert_real_backend_xctest_results_json <"#{extended.path}"
          if MAVIO_RUN_REAL_BACKEND_EXTENDED_TESTS=1 \
               assert_real_backend_xctest_results_json <"#{core_only.path}" >/dev/null 2>&1; then
            printf 'CORE-only XCTest result was accepted for EXTENDED run\n' >&2
            exit 1
          fi
        BASH
        file.close

        stdout, stderr, status = Open3.capture3("bash", file.path)
        assert(status.success?, "run-real-backend-tests.sh EXTENDED execution guard probe failed: #{stdout}\n#{stderr}")
      end
    end
  end
end

def xcresult_test_nodes_json(suite_tests, omitted_tests: [], test_result_overrides: {}, zero_test_suites: [])
  omitted_tests = omitted_tests.to_set
  zero_test_suites = zero_test_suites.to_set
  nodes = suite_tests.map do |suite, tests|
    {
      "nodeType" => "Test Suite",
      "name" => suite,
      "result" => "Passed",
      "children" => tests.reject do |test|
        zero_test_suites.include?(suite) || omitted_tests.include?("#{suite}.#{test}")
      end.map do |test|
        {
          "nodeType" => "Test Case",
          "name" => test,
          "result" => test_result_overrides.fetch("#{suite}.#{test}", "Passed"),
          "children" => []
        }
      end
    }
  end
  JSON.generate("testNodes" => nodes)
end

def write_g2a_executable(path, contents)
  File.write(path, contents)
  FileUtils.chmod(0o755, path)
  _stdout, stderr, status = Open3.capture3(G2A_BASH, "--noprofile", "--norc", "-n", path)
  with_g2a_failure_stage(:syntax) do
    assert(status.success?, "invalid G2-A executable fixture #{File.basename(path)}: #{stderr}")
  end
end

def assert_g2a_xctest_phase_behavior(runner_source:, runner_name:, phase:, suite_tests:, label:, coverage: false, env: {})
  first_suite, first_tests = suite_tests.first
  skipped_test = "#{first_suite}.#{first_tests.first}"
  missing_test = "#{first_suite}.#{first_tests.last}"
  passed_json = xcresult_test_nodes_json(suite_tests)
  skipped_json = xcresult_test_nodes_json(
    suite_tests,
    test_result_overrides: { skipped_test => "Skipped" }
  )
  failed_json = xcresult_test_nodes_json(
    suite_tests,
    test_result_overrides: { skipped_test => "Failed" }
  )
  missing_json = xcresult_test_nodes_json(
    suite_tests,
    omitted_tests: [missing_test]
  )
  zero_json = xcresult_test_nodes_json(
    suite_tests,
    zero_test_suites: [first_suite]
  )

  Dir.mktmpdir("#{label}-xctest-phase") do |tmpdir|
    fixtures = {
      "passed" => passed_json,
      "skipped" => skipped_json,
      "failed" => failed_json,
      "missing" => missing_json,
      "zero" => zero_json
    }
    fixture_paths = fixtures.each_with_object({}) do |(name, json), paths|
      paths[name] = File.join(tmpdir, "#{name}.json")
      File.write(paths[name], json)
    end
    runner = write_g2a_runner_fixture(
      runner_source,
      runner_name: runner_name,
      override: "",
      tmpdir: tmpdir,
      label: "#{label} behavior"
    )
    bin_dir = File.join(tmpdir, "bin")
    FileUtils.mkdir_p(bin_dir)
    write_g2a_executable(File.join(bin_dir, "xcodebuild"), <<~'BASH')
      #!/usr/bin/env bash
      set -euo pipefail
      printf 'synthetic xcodebuild passed\n'
    BASH
    write_g2a_executable(File.join(bin_dir, "xcrun"), <<~'BASH')
      #!/usr/bin/env bash
      set -euo pipefail
      if [[ "${1:-}" == "xcresulttool" ]]; then
        cat "$G2A_XCRESULT_JSON"
      elif [[ "${1:-}" == "xccov" && " $* " == *" --json "* ]]; then
        cat "$G2A_XCCOV_JSON"
      elif [[ "${1:-}" == "xccov" ]]; then
        printf 'synthetic xccov report\n'
      else
        printf 'unexpected xcrun invocation: %s\n' "$*" >&2
        exit 2
      fi
    BASH

    coverage_env = {}
    if coverage
      source_paths = %w[
        Mavio/Networking/G2ACoverage.swift
        Mavio/Requests/G2ACoverage.swift
        Mavio/App/ContentView.swift
        Mavio/Domain/UserCore.swift
      ].map { |path| File.join(tmpdir, "mavio_ios", path) }
      source_paths.each do |source_path|
        FileUtils.mkdir_p(File.dirname(source_path))
        File.write(source_path, "struct G2ACoverage {}\n")
      end
      coverage_json = File.join(tmpdir, "coverage.json")
      File.write(coverage_json, JSON.generate(
        "targets" => [{
          "name" => "Mavio.app",
          "lineCoverage" => 1.0,
          "coveredLines" => 1,
          "executableLines" => 1,
          "files" => source_paths.map do |source_path|
            { "path" => source_path, "coveredLines" => 1, "executableLines" => 1 }
          end
        }]
      ))
      coverage_env = {
        "G2A_XCCOV_JSON" => coverage_json,
        "MAVIO_IOS_APP_COVERAGE_MIN_PERCENT" => "0",
        "MAVIO_IOS_APP_CRITICAL_COVERAGE_MIN_PERCENT" => "0",
        "MAVIO_IOS_APP_CRITICAL_COVERAGE_PATTERNS" => "Mavio/Networking/G2ACoverage.swift"
      }
    end

    statuses = fixtures.each_with_object({}) do |(name, _json), results|
      stdout, stderr, status = run_g2a_phase(
        runner,
        phase,
        tmpdir: tmpdir,
        env: env.merge(coverage_env).merge(
          "PATH" => "#{bin_dir}:#{G2A_SYSTEM_PATH}",
          "MAVIO_IOS_TEST_DESTINATION" => "platform=iOS Simulator,name=G2A",
          "G2A_XCRESULT_JSON" => fixture_paths.fetch(name)
        )
      )
      results[name] = [status.success?, stdout, stderr]
    end
    with_g2a_failure_stage(:behavior) do
      assert(statuses.fetch("passed").first,
             "#{label} passed phase fixture failed: #{statuses.fetch("passed").drop(1).join("\n")}")
      accepted = %w[skipped failed missing zero].select { |name| statuses.fetch(name).first }
      assert(accepted.empty?, "#{label} phase accepted rejected XCTest fixture(s): #{accepted.join(", ")}")
    end
  end
end

def assert_ios_app_xctest_guard_behavior
  body = script("Scripts/run-network-unit-tests.sh")
  runner = File.join(ROOT, "Scripts/run-network-unit-tests.sh")
  test_source = script("MavioTests/NetworkWiringTests.swift")
  missing_source_tests = IOS_APP_NETWORK_WIRING_REQUIRED_TESTS.reject do |test_name|
    method_name = test_name.delete_suffix("()")
    test_source.match?(/\bfunc\s+#{Regexp.escape(method_name)}\s*\(/)
  end
  assert(missing_source_tests.empty?,
         "iOS app required-test manifest references missing NetworkWiringTests methods: #{missing_source_tests.join(", ")}")

  G2A_PROFILES.each do |profile|
    profile_name = profile.fetch(:name)
    profile_env = profile.fetch(:env)
    function = nil
    phase = nil
    Dir.mktmpdir("g2a-unit-effective-functions") do |tmpdir|
      function = runtime_shell_function(
        runner,
        "assert_ios_app_xctest_executed",
        tmpdir: tmpdir,
        label: "iOS app unit guard [#{profile_name}]",
        env: profile_env
      )
      phase = runtime_shell_function(
        runner,
        "phase_ios_app_network_wiring_tests",
        tmpdir: tmpdir,
        label: "iOS app unit phase [#{profile_name}]",
        env: profile_env
      )
    end

  assert(phase.include?("-resultBundlePath"),
         "run-network-unit-tests.sh iOS app XCTest phase must write an xcresult bundle")
  assert(phase.include?('assert_ios_app_xctest_executed "$result_bundle"'),
         "run-network-unit-tests.sh iOS app XCTest phase must invoke the structured XCTest execution guard on its result bundle")
  assert(function.include?("xcrun xcresulttool get test-results tests"),
         "run-network-unit-tests.sh iOS app XCTest guard must parse structured xcresult test results")
  assert(function.include?('"nodeType"] == "Test Suite"') &&
         function.include?('"result"].to_s') &&
         function.include?('"Passed"'),
         "run-network-unit-tests.sh iOS app XCTest guard must require required suites to have Passed result")
  assert(function.include?('"NetworkWiringTests"') &&
         function.include?('"RealBackendConfigurationTests"'),
         "run-network-unit-tests.sh iOS app XCTest guard must assert both required suite names")
  assert(function.include?('"nodeType"] == "Test Case"') &&
         function.include?("required_tests.fetch(current_suite") &&
         function.include?("testDefaultAPIClientSessionInvalidationDrivesLoginRequiredState") &&
         function.include?("testAppAuthSessionCoordinatorUsesStateOnlySessionInvalidationContract") &&
         function.include?("testAppAuthSessionCoordinatorOverlappingPublicRefreshFailureClearsCurrentGeneration"),
         "run-network-unit-tests.sh iOS app XCTest guard must assert required test case names scoped to their suite")
  assert(!function.include?("grep"),
         "run-network-unit-tests.sh iOS app XCTest guard must not trust spoofable xcodebuild logs")
  overlapping_public_failure_test = extract_braced_declaration(
    test_source,
    "func testAppAuthSessionCoordinatorOverlappingPublicRefreshFailureClearsCurrentGeneration",
    "NetworkWiringTests.testAppAuthSessionCoordinatorOverlappingPublicRefreshFailureClearsCurrentGeneration"
  )
  assert(overlapping_public_failure_test.include?("await coordinator.handleRefreshFailure()") &&
         overlapping_public_failure_test.include?("await userCore.loginRequired()") &&
         overlapping_public_failure_test.include?("XCTAssertTrue(loginRequired)") &&
         overlapping_public_failure_test.include?("XCTAssertNil(storedToken)"),
         "NetworkWiringTests must keep a behavior-bearing public no-gate overlapping refresh-failure test")
  assert_g2a_xctest_phase_behavior(
    runner_source: body,
    runner_name: "run-network-unit-tests.sh",
    phase: "phase_ios_app_network_wiring_tests",
    suite_tests: {
      "NetworkWiringTests" => IOS_APP_NETWORK_WIRING_REQUIRED_TESTS,
      "RealBackendConfigurationTests" => IOS_APP_REAL_BACKEND_CONFIGURATION_REQUIRED_TESTS
    },
    label: "run-network-unit-tests.sh iOS app [#{profile_name}]",
    env: profile_env
  )
  end
end

def assert_exact_jdk17_selection_behavior
  runner = File.join(ROOT, "Scripts/run-network-unit-tests.sh")
  coverage_runner = File.join(ROOT, "Scripts/run-network-coverage.sh")

  Dir.mktmpdir("network-jdk17-selection") do |tmpdir|
    create_fake_jdk = lambda do |name, major|
      home = File.join(tmpdir, name)
      java = File.join(home, "bin/java")
      FileUtils.mkdir_p(File.dirname(java))
      File.write(java, <<~BASH)
        #!/usr/bin/env bash
        if [[ "$*" == *"-XshowSettings:properties"* ]]; then
          printf '    java.home = #{home}\n' >&2
        fi
        printf 'openjdk version "#{major}.0.9"\n' >&2
      BASH
      FileUtils.chmod(0o755, java)
      home
    end

    jdk21 = create_fake_jdk.call("jdk21", 21)
    jdk17 = create_fake_jdk.call("jdk17", 17)
    stdout, stderr, status = Open3.capture3(
      { "JAVA_HOME" => jdk21 },
      runner, "__find_jdk17_home", jdk21, jdk17
    )
    assert(status.success? && stdout == jdk17,
           "run-network-unit-tests.sh must select exact JDK 17 over an incoming newer JDK: #{stdout}\n#{stderr}")

    _stdout, _stderr, status = Open3.capture3(
      { "JAVA_HOME" => jdk21 },
      runner, "__find_jdk17_home", jdk21
    )
    assert(!status.success?,
           "run-network-unit-tests.sh must reject candidate sets without an exact JDK 17")

    stdout, stderr, status = Open3.capture3(
      { "JAVA_HOME" => "", "PATH" => "#{File.join(jdk17, "bin")}:/usr/bin:/bin" },
      runner, "__java_home_from_path"
    )
    assert(status.success? && stdout == jdk17,
           "run-network-unit-tests.sh PATH fallback must print the concrete exact-17 java.home: #{stdout}\n#{stderr}")

    divergent_shim = create_fake_jdk.call("jdk17-shim", 17)
    File.write(File.join(divergent_shim, "bin/java"), <<~BASH)
      #!/usr/bin/env bash
      if [[ "$*" == *"-XshowSettings:properties"* ]]; then
        printf '    java.home = #{jdk21}\n' >&2
      fi
      printf 'openjdk version "17.0.9"\n' >&2
    BASH
    FileUtils.chmod(0o755, File.join(divergent_shim, "bin/java"))

    [runner, coverage_runner].each do |script_path|
      stdout, stderr, status = Open3.capture3(
        { "JAVA_HOME" => "", "PATH" => "#{File.join(divergent_shim, "bin")}:/usr/bin:/bin" },
        script_path, "__java_home_from_path"
      )
      assert(!status.success? && stdout.empty?,
             "#{File.basename(script_path)} must reject a Java 17 PATH shim whose java.home resolves to a non-17 JDK: #{stdout}\n#{stderr}")
    end
  end
end

def assert_ios_package_swift_test_guard_behavior
  body = script("Scripts/run-network-unit-tests.sh")
  runner_path = File.join(ROOT, "Scripts/run-network-unit-tests.sh")
  G2A_PROFILES.each do |profile|
  profile_name = profile.fetch(:name)
  profile_env = profile.fetch(:env)
  filter_function = nil
  function = nil
  phase = nil
  required_filters = nil
  Dir.mktmpdir("g2a-package-effective-functions") do |tmpdir|
    required_filters = runtime_package_filters(
      runner_path,
      tmpdir: tmpdir,
      label: "iOS package behavior registry [#{profile_name}]",
      env: profile_env
    )
    filter_function = runtime_shell_function(
      runner_path,
      "ios_package_required_swift_test_filters",
      tmpdir: tmpdir,
      label: "iOS package filter function [#{profile_name}]",
      env: profile_env
    )
    function = runtime_shell_function(
      runner_path,
      "assert_ios_package_swift_tests_executed",
      tmpdir: tmpdir,
      label: "iOS package guard [#{profile_name}]",
      env: profile_env
    )
    phase = runtime_shell_function(
      runner_path,
      "phase_ios_package_tests",
      tmpdir: tmpdir,
      label: "iOS package phase [#{profile_name}]",
      env: profile_env
    )
  end

  assert(phase.include?("ios-package-swift-test-output.log") &&
         phase.include?("assert_ios_package_swift_tests_executed"),
         "run-network-unit-tests.sh iOS package phase must capture SwiftPM output and assert required tests execute independently")
  assert(function.include?("swift test --package-path Packages/MavioNetwork list") &&
         function.include?('exact_identifier="MavioNetworkTests.$filter"') &&
         function.include?("Regexp.escape") &&
         function.include?('swift test --package-path Packages/MavioNetwork --filter "$anchored_filter"') &&
         function.include?("Executed 0 tests") &&
         function.include?("Executed 1 test, with 0 failures") &&
         !function.include?("' passed"),
         "run-network-unit-tests.sh iOS package guard must list exact required SwiftPM tests and execute them through anchored filters")

  assert(required_filters == IOS_PACKAGE_REQUIRED_SWIFT_TEST_FILTERS,
         "run-network-unit-tests.sh effective iOS package filters [#{profile_name}] differ from the required mirror")
  required_filters.each do |filter|
    assert(filter_function.include?(filter), "run-network-unit-tests.sh iOS package required filters missing #{filter}")
  end

  Dir.mktmpdir("ios-package-required-test-phase") do |tmpdir|
    runner = write_g2a_runner_fixture(
      body,
      runner_name: "run-network-unit-tests.sh",
      override: "",
      tmpdir: tmpdir,
      label: "iOS package behavior"
    )
    bin_dir = File.join(tmpdir, "bin")
    FileUtils.mkdir_p(bin_dir)
    listed_tests = required_filters.map do |filter|
      <<~BASH.chomp
        if [[ "${G2A_PACKAGE_CASE:-passed}" != "missing" || "#{filter}" != "$G2A_PACKAGE_TARGET" ]]; then
          printf '%s\\n' 'MavioNetworkTests.#{filter}'
        fi
      BASH
    end.join("\n")
    write_g2a_executable(File.join(bin_dir, "swift"), <<~BASH)
      #!/usr/bin/env bash
      set -euo pipefail
      printf '%s\\n' "${MAVIO_NETWORK_CONTRACT_FIXTURES:-}" >> "$G2A_FIXTURE_ENV_LOG"
      mode="run"
      filter=""
      while [[ "$#" -gt 0 ]]; do
        case "$1" in
          list) mode="list"; shift ;;
          --filter) filter="$2"; shift 2 ;;
          *) shift ;;
        esac
      done
      if [[ "$mode" == "list" ]]; then
      #{listed_tests.lines.map { |line| "  #{line}" }.join}
        exit 0
      fi
      if [[ -n "$filter" && "$filter" == *"${G2A_PACKAGE_TARGET#*/}"* ]]; then
        case "${G2A_PACKAGE_CASE:-passed}" in
          skipped) printf "Executed 1 test, with 1 test skipped and 0 failures (0 unexpected)\\n" ;;
          failed) printf "Executed 1 test, with 1 failure (0 unexpected)\\n" ;;
          zero) printf "Executed 0 tests, with 0 failures (0 unexpected)\\n" ;;
          *) printf "Executed 1 test, with 0 failures (0 unexpected)\\n" ;;
        esac
      else
        printf "Executed 1 test, with 0 failures (0 unexpected)\\n"
      fi
    BASH

    cases = {
      "passed" => required_filters.fetch(0),
      "missing" => required_filters.fetch(3),
      "zero" => required_filters.fetch(4),
      "skipped" => required_filters.fetch(5),
      "failed" => required_filters.fetch(6)
    }
    fixture_log = File.join(tmpdir, "package-fixture-env.log")
    spoofed_fixture_root = "/tmp/spoofed-fixtures"
    fixture_env = profile_env.merge(
      "PATH" => "#{bin_dir}:#{G2A_SYSTEM_PATH}",
      "MAVIO_NETWORK_CONTRACT_FIXTURES" => spoofed_fixture_root,
      "G2A_FIXTURE_ENV_LOG" => fixture_log
    )
    statuses = cases.each_with_object({}) do |(name, target), results|
      stdout, stderr, status = run_g2a_phase(
        runner,
        "phase_ios_package_tests",
        tmpdir: tmpdir,
        env: fixture_env.merge(
          "G2A_PACKAGE_CASE" => name,
          "G2A_PACKAGE_TARGET" => target
        )
      )
      results[name] = [status.success?, stdout, stderr]
    end
    same_shell_stdout, same_shell_stderr, same_shell_status = run_g2a_phase_in_calling_shell(
      runner,
      "phase_ios_package_tests",
      spoofed_fixture_root: spoofed_fixture_root,
      tmpdir: tmpdir,
      env: fixture_env.merge(
        "G2A_PACKAGE_CASE" => "passed",
        "G2A_PACKAGE_TARGET" => required_filters.fetch(0)
      )
    )
    with_g2a_failure_stage(:behavior) do
      assert(statuses.fetch("passed").first,
             "iOS package passed phase fixture [#{profile_name}] failed: #{statuses.fetch("passed").drop(1).join("\n")}")
      accepted = %w[missing zero skipped failed].select { |name| statuses.fetch(name).first }
      assert(accepted.empty?,
             "iOS package phase [#{profile_name}] accepted rejected fixture(s): #{accepted.join(", ")}")
      assert(same_shell_status.success?,
             "iOS package phase [#{profile_name}] did not restore its calling-shell fixture environment: #{same_shell_stdout}\n#{same_shell_stderr}")
      fixture_values = File.readlines(fixture_log, chomp: true)
      expected_fixture_root = File.join(File.realpath(File.dirname(File.dirname(runner))), "NetworkContractFixtures")
      assert(!fixture_values.empty? && fixture_values.all? { |value| value == expected_fixture_root },
             "iOS package phase [#{profile_name}] SwiftPM subprocesses must use canonical fixtures: #{fixture_values.inspect}")
    end
  end
  end
end

def assert_ios_app_coverage_xctest_guard_behavior
  body = script("Scripts/run-network-coverage.sh")
  runner = File.join(ROOT, "Scripts/run-network-coverage.sh")
  G2A_PROFILES.each do |profile|
    profile_name = profile.fetch(:name)
    profile_env = profile.fetch(:env)
    function = nil
    phase = nil
    Dir.mktmpdir("g2a-coverage-effective-functions") do |tmpdir|
      function = runtime_shell_function(
        runner,
        "assert_ios_app_coverage_xctest_executed",
        tmpdir: tmpdir,
        label: "iOS app coverage guard [#{profile_name}]",
        env: profile_env
      )
      phase = runtime_shell_function(
        runner,
        "phase_ios_app_coverage",
        tmpdir: tmpdir,
        label: "iOS app coverage phase [#{profile_name}]",
        env: profile_env
      )
    end

  assert(phase.include?("-resultBundlePath"),
         "run-network-coverage.sh iOS app coverage phase must write an xcresult bundle")
  assert(phase.include?('assert_ios_app_coverage_xctest_executed "$IOS_APP_RESULT_BUNDLE"'),
         "run-network-coverage.sh iOS app coverage phase must invoke the structured XCTest execution guard on its result bundle")
  assert(function.include?("xcrun xcresulttool get test-results tests"),
         "run-network-coverage.sh iOS app coverage guard must parse structured xcresult test results")
  assert(function.include?('"nodeType"] == "Test Suite"') &&
         function.include?('"result"].to_s') &&
         function.include?('"Passed"'),
         "run-network-coverage.sh iOS app coverage guard must require required suites to have Passed result")
  assert(function.include?('"NetworkWiringTests"'),
         "run-network-coverage.sh iOS app coverage guard must assert required suite names")
  assert(function.include?('"nodeType"] == "Test Case"') &&
         function.include?("required_tests.fetch(current_suite") &&
         function.include?("testAppAuthSessionCoordinatorUsesStateOnlySessionInvalidationContract") &&
         function.include?("testAppAuthSessionCoordinatorOverlappingPublicRefreshFailureClearsCurrentGeneration"),
         "run-network-coverage.sh iOS app coverage guard must assert required test case names scoped to their suite")
  assert(!function.include?("grep"),
         "run-network-coverage.sh iOS app coverage guard must not trust spoofable xcodebuild logs")
  assert_g2a_xctest_phase_behavior(
    runner_source: body,
    runner_name: "run-network-coverage.sh",
    phase: "phase_ios_app_coverage",
    suite_tests: {
      "NetworkWiringTests" => IOS_APP_NETWORK_WIRING_REQUIRED_TESTS
    },
    label: "run-network-coverage.sh iOS app coverage [#{profile_name}]",
    coverage: true,
    env: profile_env
  )
  end
end

def assert_junit_execution_guard_behavior
  body = script("Scripts/run-cross-platform-network-tests.sh")
  function = extract_shell_function(body, "assert_junit_test_executed")
  now = Time.now.to_i

  Tempfile.create(["junit-wrong-method", ".xml"]) do |wrong_method|
    wrong_method.write('<testsuite><testcase classname="com.mavio.network.RealBackendLifecycleSmokeTest" name="notTheLifecycleMethod"/></testsuite>')
    wrong_method.close

      Tempfile.create(["junit-skipped", ".xml"]) do |skipped|
        skipped.write('<testsuite><testcase classname="com.mavio.network.RealBackendLifecycleSmokeTest" name="real backend disposable account lifecycle"><skipped/></testcase></testsuite>')
        skipped.close

        Tempfile.create(["junit-failure", ".xml"]) do |failure|
          failure.write('<testsuite><testcase classname="com.mavio.network.RealBackendLifecycleSmokeTest" name="real backend disposable account lifecycle"><failure message="boom"/></testcase></testsuite>')
          failure.close

          Tempfile.create(["junit-error", ".xml"]) do |error|
            error.write('<testsuite><testcase classname="com.mavio.network.RealBackendLifecycleSmokeTest" name="real backend disposable account lifecycle"><error message="boom"/></testcase></testsuite>')
            error.close

            Tempfile.create(["junit-passed", ".xml"]) do |passed|
              passed.write('<testsuite><testcase classname="com.mavio.network.RealBackendLifecycleSmokeTest" name="real backend disposable account lifecycle"/></testsuite>')
              passed.close

              Tempfile.create(["junit-guard-validation", ".sh"]) do |file|
                file.write(<<~BASH)
                  #!/usr/bin/env bash
                  set -euo pipefail
                  #{function}
                  if assert_junit_test_executed "#{wrong_method.path}" "com.mavio.network.RealBackendLifecycleSmokeTest" "real backend disposable account lifecycle" "#{now}" "probe" >/dev/null 2>&1; then
                    printf 'wrong JUnit method was accepted\\n' >&2
                    exit 1
                  fi
                  if assert_junit_test_executed "#{skipped.path}" "com.mavio.network.RealBackendLifecycleSmokeTest" "real backend disposable account lifecycle" "#{now}" "probe" >/dev/null 2>&1; then
                    printf 'skipped JUnit testcase was accepted\\n' >&2
                    exit 1
                  fi
                  if assert_junit_test_executed "#{failure.path}" "com.mavio.network.RealBackendLifecycleSmokeTest" "real backend disposable account lifecycle" "#{now}" "probe" >/dev/null 2>&1; then
                    printf 'failing JUnit testcase was accepted\\n' >&2
                    exit 1
                  fi
                  if assert_junit_test_executed "#{error.path}" "com.mavio.network.RealBackendLifecycleSmokeTest" "real backend disposable account lifecycle" "#{now}" "probe" >/dev/null 2>&1; then
                    printf 'errored JUnit testcase was accepted\\n' >&2
                    exit 1
                  fi
                  assert_junit_test_executed "#{passed.path}" "com.mavio.network.RealBackendLifecycleSmokeTest" "real backend disposable account lifecycle" "#{now}" "probe"
                BASH
                file.close

                stdout, stderr, status = Open3.capture3("bash", file.path)
                assert(status.success?, "run-cross-platform-network-tests.sh JUnit execution guard probe failed: #{stdout}\n#{stderr}")
              end
            end
          end
        end
      end
    end
end

def assert_cross_platform_runner_timeout_shape
  body = script("Scripts/run-cross-platform-network-tests.sh")
  assert(body.include?("PHASE_CLEANUP_GRACE_SECONDS"),
         "run-cross-platform-network-tests.sh must keep a bounded outer phase timeout with cleanup grace")
  assert(body.include?("PHASE_TIMEOUT_MULTIPLIER"),
         "run-cross-platform-network-tests.sh must use an emergency outer timeout multiplier, not only child timeout plus cleanup grace")
  assert(body.include?("timeout_seconds * PHASE_TIMEOUT_MULTIPLIER"),
         "run-cross-platform-network-tests.sh run_phase must calculate emergency timeout from a multiplied child budget")
  assert(body.include?("require_positive_integer \"MAVIO_PHASE_TIMEOUT_MULTIPLIER\""),
         "run-cross-platform-network-tests.sh must reject non-numeric phase timeout overrides")
  assert(body.include?("phase_outer_timeout_seconds \"$phase_function\" \"$timeout_seconds\""),
         "run-cross-platform-network-tests.sh run_phase must delegate outer timeout calculation to phase-specific budgets")
  assert(body.include?("android_instrumentation)") &&
         body.include?("ANDROID_BOOT_TIMEOUT_SECONDS * 2") &&
         body.include?("timeout_seconds * 2") &&
         body.include?("ANDROID_ADB_OPERATION_TIMEOUT_SECONDS * 6") &&
         body.include?("PHASE_CLEANUP_GRACE_SECONDS * 3"),
         "run-cross-platform-network-tests.sh must budget Android instrumentation for boot, install, test, adb cleanup, diagnostics, and cleanup grace")
  assert(body.match?(/collect_android_diagnostics\(\).*?run_with_timeout "\$ANDROID_ADB_OPERATION_TIMEOUT_SECONDS".*?\$ADB" devices -l.*?run_with_timeout "\$ANDROID_ADB_OPERATION_TIMEOUT_SECONDS".*?\$ADB" logcat/m),
         "run-cross-platform-network-tests.sh must bound Android diagnostic adb/logcat collection")
  run_phase = extract_shell_function(body, "run_phase")
  assert(run_phase.include?('run_with_timeout "$outer_timeout_seconds"') &&
         run_phase.include?("env \\") &&
         run_phase.include?('MAVIO_TEST_LOG_DIR="$LOG_DIR"') &&
         run_phase.include?('MAVIO_TEST_VERIFICATION_CODE_FILE="$VERIFICATION_CODE_FILE"') &&
         run_phase.include?('"$BASH" "$SCRIPT_PATH" __run_phase_function'),
         "run-cross-platform-network-tests.sh run_phase must wrap child phases in run_with_timeout")
  assert(body.include?("ANDROID_ADB_OPERATION_TIMEOUT_SECONDS"),
         "run-cross-platform-network-tests.sh must bound Android app-private secret adb operations")
  assert(body.scan('"$ADB" shell run-as com.mavio.androidtest').length == 1,
         "run-cross-platform-network-tests.sh must route app-private run-as operations through the timeout helper")
  assert(body.include?("adb_run_as_with_timeout sh -c 'umask 077; cat > files/mavio-real-backend-verification-code.txt; chmod 600 files/mavio-real-backend-verification-code.txt'"),
         "run-cross-platform-network-tests.sh must write the Android verification code through the timeout helper with restrictive permissions")
end

def assert_timeout_temp_files_cleaned_on_interrupt(path)
  body = script(path)
  run_with_timeout = extract_shell_function(body, "run_with_timeout")
  assert(body.include?("timeout_temp_files=()"),
         "#{path} must track timeout temp files for process-level cleanup")
  assert(body.include?("cleanup_timeout_temp_files"),
         "#{path} must define timeout temp-file cleanup")
  assert(run_with_timeout.include?('timeout_temp_files+=("$stdout_file" "$stderr_file")'),
         "#{path} run_with_timeout must register stdout/stderr temp files before running child commands")
  assert(run_with_timeout.scan('cleanup_timeout_temp_files "$stdout_file" "$stderr_file"').length >= 2,
         "#{path} run_with_timeout must clean stdout/stderr temp files on every return path")
end

def assert_cross_platform_emulator_cleanup_is_bounded
  body = script("Scripts/run-cross-platform-network-tests.sh")
  cleanup = extract_shell_function(body, "cleanup_emulator")
  assert(body.include?("wait_for_emulator_exit()"),
         "run-cross-platform-network-tests.sh must bound waiting for emulator process exit")
  assert(cleanup.include?('"$ADB" emu kill'),
         "run-cross-platform-network-tests.sh cleanup must ask adb to kill the emulator first")
  assert(cleanup.include?('wait_for_emulator_exit "$ANDROID_ADB_OPERATION_TIMEOUT_SECONDS"'),
         "run-cross-platform-network-tests.sh cleanup must wait a bounded time after adb emu kill")
  assert(cleanup.include?('kill -TERM "$EMULATOR_PID"') && cleanup.include?('kill -KILL "$EMULATOR_PID"'),
         "run-cross-platform-network-tests.sh cleanup must fall back to process TERM/KILL")
end

def assert_cross_platform_release_gate_platform_skips_fail_closed
  path = "Scripts/run-cross-platform-network-tests.sh"
  body = script(path)
  [
    ["MAVIO_SKIP_IOS", "iOS"],
    ["MAVIO_SKIP_ANDROID", "Android"]
  ].each do |env_name, platform|
    assert(body.include?('MAVIO_RELEASE_GATE:-}" == "1"') &&
           body.include?(%("${#{env_name}:-}" == "1")) &&
           body.include?("refusing to pass with MAVIO_RELEASE_GATE=1 and #{env_name}=1"),
           "#{path} must fail closed when release-gate #{platform} phases are skipped")
  end

  [
    ["MAVIO_SKIP_IOS", "MAVIO_SKIP_ANDROID"],
    ["MAVIO_SKIP_ANDROID", "MAVIO_SKIP_IOS"]
  ].each do |skip_env, other_env|
    env = {
      "MAVIO_RELEASE_GATE" => "1",
      "MAVIO_TEST_BASE_URL" => "https://release-gate.example.test",
      skip_env => "1",
      other_env => "0",
      "MAVIO_SKIP_DEVICE_TESTS" => "0",
      "MAVIO_TEST_VERIFICATION_CODE" => "111111"
    }
    stdout, stderr, status = Open3.capture3(env, "bash", File.join(ROOT, path))
    combined = "#{stdout}\n#{stderr}"
    assert(!status.success?, "#{path} accepted MAVIO_RELEASE_GATE=1 #{skip_env}=1")
    assert(combined.include?("refusing to pass with MAVIO_RELEASE_GATE=1 and #{skip_env}=1"),
           "#{path} did not report the release-gate #{skip_env} rejection before test phases")
  end

  env = {
    "MAVIO_RELEASE_GATE" => "1",
    "MAVIO_TEST_BASE_URL" => "https://release-gate.example.test",
    "MAVIO_SKIP_IOS" => "0",
    "MAVIO_SKIP_ANDROID" => "0",
    "MAVIO_SKIP_DEVICE_TESTS" => "1",
    "MAVIO_TEST_VERIFICATION_CODE" => "111111"
  }
  stdout, stderr, status = Open3.capture3(env, "bash", File.join(ROOT, path))
  combined = "#{stdout}\n#{stderr}"
  assert(!status.success?, "#{path} accepted MAVIO_RELEASE_GATE=1 MAVIO_SKIP_DEVICE_TESTS=1")
  assert(combined.include?("refusing to pass with MAVIO_RELEASE_GATE=1 and MAVIO_SKIP_DEVICE_TESTS=1"),
         "#{path} did not report the release-gate device skip rejection before test phases")
end

def assert_network_strict_evidence_behavior
  [
    ["Scripts/run-network-unit-tests.sh", "MAVIO_SKIP_IOS"],
    ["Scripts/run-network-unit-tests.sh", "MAVIO_SKIP_ANDROID"],
    ["Scripts/run-network-coverage.sh", "MAVIO_SKIP_IOS"],
    ["Scripts/run-network-coverage.sh", "MAVIO_SKIP_ANDROID"]
  ].each do |path, skip_env|
    env = {
      "MAVIO_NETWORK_STRICT_EVIDENCE" => "1",
      skip_env => "1"
    }
    stdout, stderr, status = Open3.capture3(env, "bash", File.join(ROOT, path))
    combined = "#{stdout}\n#{stderr}"
    assert(!status.success?, "#{path} accepted MAVIO_NETWORK_STRICT_EVIDENCE=1 #{skip_env}=1")
    assert(
      combined.include?("refusing to pass with MAVIO_NETWORK_STRICT_EVIDENCE=1 and #{skip_env}=1"),
      "#{path} did not report strict-evidence #{skip_env} rejection before test phases"
    )
  end

  [
    "MAVIO_IOS_PACKAGE_COVERAGE_MIN_PERCENT",
    "MAVIO_IOS_PACKAGE_CRITICAL_COVERAGE_MIN_PERCENT",
    "MAVIO_IOS_PACKAGE_CRITICAL_COVERAGE_PATTERNS",
    "MAVIO_IOS_APP_COVERAGE_TARGET_NAME",
    "MAVIO_IOS_APP_COVERAGE_MIN_PERCENT",
    "MAVIO_IOS_APP_CRITICAL_COVERAGE_MIN_PERCENT",
    "MAVIO_IOS_APP_CRITICAL_COVERAGE_PATTERNS"
  ].each do |env_name|
    env = {
      "MAVIO_NETWORK_STRICT_EVIDENCE" => "1",
      env_name => "0"
    }
    stdout, stderr, status = Open3.capture3(env, "bash", File.join(ROOT, "Scripts/run-network-coverage.sh"))
    combined = "#{stdout}\n#{stderr}"
    assert(!status.success?, "run-network-coverage.sh accepted strict-evidence #{env_name} override")
    assert(
      combined.include?("refusing to pass with MAVIO_NETWORK_STRICT_EVIDENCE=1 and #{env_name} override"),
      "run-network-coverage.sh did not report strict-evidence #{env_name} override rejection before test phases"
    )
  end
end

def assert_release_gate_runner_requires_explicit_base_url(path)
  env = {
    "MAVIO_RELEASE_GATE" => "1",
    "MAVIO_SKIP_IOS" => "1",
    "MAVIO_SKIP_ANDROID" => "0",
    "MAVIO_SKIP_DEVICE_TESTS" => "0",
    "MAVIO_TEST_VERIFICATION_CODE" => "111111"
  }
  stdout, stderr, status = Open3.capture3(
    env,
    "env",
    "-u", "MAVIO_TEST_BASE_URL",
    "-u", "MAVIO_REAL_BACKEND_BASE_URL",
    "bash",
    File.join(ROOT, path)
  )
  combined = "#{stdout}\n#{stderr}"
  assert(!status.success?, "#{path} accepted MAVIO_RELEASE_GATE=1 without an explicit base URL")
  assert(combined.include?("MAVIO_RELEASE_GATE=1 requires MAVIO_TEST_BASE_URL or MAVIO_REAL_BACKEND_BASE_URL"),
         "#{path} did not report the release-gate base-url rejection before test phases")
end

def assert_release_gate_runner_rejects_default_verification_code(path)
  env = {
    "MAVIO_RELEASE_GATE" => "1",
    "MAVIO_TEST_BASE_URL" => "https://release-gate.example.test",
    "MAVIO_ALLOW_DEFAULT_TEST_VERIFICATION_CODE" => "1",
    "MAVIO_SKIP_IOS" => "1",
    "MAVIO_SKIP_ANDROID" => "0",
    "MAVIO_SKIP_DEVICE_TESTS" => "0"
  }
  stdout, stderr, status = Open3.capture3(
    env,
    "env",
    "-u", "MAVIO_TEST_VERIFICATION_CODE",
    "-u", "MAVIO_REAL_BACKEND_VERIFICATION_CODE",
    "-u", "MAVIO_TEST_VERIFICATION_CODE_FILE",
    "-u", "MAVIO_REAL_BACKEND_VERIFICATION_CODE_FILE",
    "bash",
    File.join(ROOT, path)
  )
  combined = "#{stdout}\n#{stderr}"
  assert(!status.success?, "#{path} accepted release-gate default verification code fallback")
  assert(combined.include?("MAVIO_RELEASE_GATE=1 requires an explicit verification code"),
         "#{path} did not report release-gate verification-code rejection before test phases")
end

def assert_real_backend_runner_defaults_to_https(path)
  body = script(path)
  assert(body.include?('DEFAULT_BASE_URL="https://testing.api.volosophy.ai"'),
         "#{path} must default real-backend tests to the Volosophy testing HTTPS origin without a port")
  assert(!body.include?('DEFAULT_BASE_URL="http://testing.api.volosophy.ai"'),
         "#{path} must not default real-backend tests to cleartext HTTP")
end

def assert_real_backend_runner_rejects_cleartext_without_opt_in(path)
  env = {
    "MAVIO_TEST_BASE_URL" => "HTTP://testing.api.mavio.ai:9000",
    "MAVIO_TEST_VERIFICATION_CODE" => "111111",
    "MAVIO_SKIP_IOS" => "1",
    "MAVIO_SKIP_ANDROID" => "0",
    "MAVIO_SKIP_DEVICE_TESTS" => "0"
  }
  stdout, stderr, status = Open3.capture3(
    env,
    "env",
    "-u", "MAVIO_ALLOW_CLEARTEXT_REAL_BACKEND",
    "bash",
    File.join(ROOT, path)
  )
  combined = "#{stdout}\n#{stderr}"
  assert(!status.success?, "#{path} accepted a cleartext real-backend base URL without explicit opt-in")
  assert(combined.include?("Cleartext real backend base URL requires MAVIO_ALLOW_CLEARTEXT_REAL_BACKEND=1"),
         "#{path} did not report the cleartext base-url rejection before test phases")
end

def assert_no_fixed_timeout_kill_sleep(path)
  body = script(path)
  function = extract_shell_function(body, "terminate_timed_out_process")
  assert(!function.match?(/^\s*sleep 2\s*$/),
         "#{path} must not use a fixed 2s TERM-to-KILL delay; use a configurable cleanup grace")
end

def assert_termination_grace_validated(path, variable_name)
  body = script(path)
  assert(body.include?("validate_positive_integer"),
         "#{path} must define positive integer validation for timeout knobs")
  assert(body.include?("validate_positive_integer \"#{variable_name}\""),
         "#{path} must validate #{variable_name} before timeout cleanup can use it")
end

def assert_real_backend_cleanup_is_bounded
  body = script("Scripts/run-real-backend-tests.sh")
  cleanup = extract_shell_function(body, "cleanup_simulator_environment")
  assert(cleanup.scan("run_with_timeout \"$DISCOVERY_TIMEOUT\" xcrun simctl spawn").length >= 4,
         "run-real-backend-tests.sh cleanup must bound simulator launchctl cleanup commands with run_with_timeout")
  assert(!body.include?("SIMCTL_CHILD_MAVIO_TEST_VERIFICATION_CODE=\"$VERIFICATION_CODE\""),
         "run-real-backend-tests.sh must not expose the verification code through SIMCTL_CHILD_MAVIO_TEST_VERIFICATION_CODE")
  assert(body.include?('launchctl unsetenv MAVIO_TEST_VERIFICATION_CODE_FILE') &&
         body.include?('launchctl setenv MAVIO_TEST_VERIFICATION_CODE "$VERIFICATION_CODE"') &&
         body.include?('unset SIMCTL_CHILD_MAVIO_TEST_VERIFICATION_CODE SIMCTL_CHILD_MAVIO_TEST_VERIFICATION_CODE_FILE'),
         "run-real-backend-tests.sh must inject the verification code through launchctl without a broken global-/tmp file path")
  assert(body.include?("SIMULATOR_CREATED_BY_RUNNER=0"),
         "run-real-backend-tests.sh must track whether it created the simulator")
  assert(cleanup.include?('if [[ "$SIMULATOR_CREATED_BY_RUNNER" -eq 1') &&
         cleanup.include?("xcrun simctl shutdown") &&
         cleanup.include?("xcrun simctl delete"),
         "run-real-backend-tests.sh cleanup must shutdown and delete runner-created simulators")
end

def assert_real_backend_parent_secret_cleanup
  runner = script("Scripts/run-cross-platform-network-tests.sh")
  ios_runner = script("Scripts/run-real-backend-tests.sh")
  real_workflow = script(".github/workflows/network-real-backend.yml")

  [
    "register_ios_simulator_secret_cleanup",
    "register_android_device_secret_cleanup",
    "cleanup_registered_ios_simulator_secrets",
    "cleanup_registered_android_device_secrets",
    "collect_phase_secret_cleanup_markers",
    "redact_phase_secret_cleanup_markers"
  ].each do |function_name|
    assert(runner.include?("#{function_name}()"),
           "run-cross-platform-network-tests.sh must define #{function_name} for parent-owned secret cleanup")
  end

  parent_cleanup = extract_shell_function(runner, "cleanup_cross_platform_environment")
  ios_cleanup = extract_shell_function(runner, "cleanup_registered_ios_simulator_secrets")
  assert(parent_cleanup.include?("cleanup_registered_ios_simulator_secrets") &&
         parent_cleanup.include?("cleanup_registered_android_device_secrets"),
         "run-cross-platform-network-tests.sh parent EXIT cleanup must remove registered simulator/device secret files")
  [
    "MAVIO_RUN_REAL_BACKEND_TESTS",
    "MAVIO_REAL_BACKEND_BASE_URL",
    "MAVIO_REAL_BACKEND_VERIFICATION_CODE",
    "MAVIO_REAL_BACKEND_VERIFICATION_CODE_FILE",
    "MAVIO_TEST_VERIFICATION_CODE",
    "MAVIO_TEST_VERIFICATION_CODE_FILE"
  ].each do |env_name|
    assert(ios_cleanup.include?(env_name),
           "run-cross-platform-network-tests.sh parent iOS cleanup must unset #{env_name}")
  end
  assert(ios_cleanup.include?("launchctl unsetenv") && ios_cleanup.include?('rm -f "$secret_file"'),
         "run-cross-platform-network-tests.sh parent iOS cleanup must unset simulator env and remove the simulator-side secret file")

  run_phase = extract_shell_function(runner, "run_phase")
  assert(run_phase.include?('collect_phase_secret_cleanup_markers "$log_file"'),
         "run-cross-platform-network-tests.sh run_phase must parse child cleanup markers after each phase")
  assert(run_phase.include?('redact_phase_secret_cleanup_markers "$log_file"'),
         "run-cross-platform-network-tests.sh run_phase must redact child cleanup markers before logs can be tailed or uploaded")
  failed_phase_context = extract_shell_function(runner, "print_failed_phase_context")
  assert(!failed_phase_context.include?('log=\'${phase_logs[$index]}\'') &&
         failed_phase_context.include?('basename "${phase_logs[$index]}"'),
         "run-cross-platform-network-tests.sh failed phase context must print log basenames, not absolute paths")
  failure_attribution = extract_shell_function(runner, "print_failure_attribution")
  assert(failure_attribution.include?('$(basename "$(phase_log "preflight")")'),
         "run-cross-platform-network-tests.sh preflight failure attribution must print log basenames, not absolute paths")

  android_instrumentation = extract_shell_function(runner, "android_instrumentation")
  assert(android_instrumentation.include?("MAVIO_ANDROID_SECRET_CLEANUP"),
         "run-cross-platform-network-tests.sh Android instrumentation phase must emit device cleanup markers for parent cleanup")
  assert(ios_runner.include?("MAVIO_SIMULATOR_SECRET_CLEANUP"),
         "run-real-backend-tests.sh must emit a simulator secret cleanup marker for the simulator-side secret file")
  configuration_index = ios_runner.index('printf "Configuring simulator test environment\n"')
  simulator_marker_index = ios_runner.index('MAVIO_SIMULATOR_SECRET_CLEANUP simulator=%s file=%s', configuration_index)
  simulator_secret_write_index = ios_runner.index('launchctl setenv MAVIO_TEST_VERIFICATION_CODE "$VERIFICATION_CODE"', configuration_index)
  assert(configuration_index && simulator_marker_index && simulator_secret_write_index &&
         simulator_marker_index < simulator_secret_write_index,
         "run-real-backend-tests.sh must register simulator secret cleanup before setting the simulator secret environment")
  assert(!ios_runner.include?('printf "Simulator ID: %s\n" "$simulator_id"'),
         "run-real-backend-tests.sh must not print raw simulator UDIDs into real-backend logs")
  assert(!ios_runner.include?('printf "Project: %s\n" "$PROJECT"'),
         "run-real-backend-tests.sh must not print raw local project paths into real-backend logs")
  assert(!runner.include?('printf "iOS repo: %s\n" "$IOS_REPO"') &&
         !runner.include?('printf "Android repo: %s\n" "$ANDROID_REPO"') &&
         !runner.include?('printf "Android SDK: %s\n" "$ANDROID_HOME_RESOLVED"') &&
         !runner.include?('printf "Logs: %s\n" "$LOG_DIR"'),
         "run-cross-platform-network-tests.sh must not print raw repo, SDK, or log-directory paths")
  assert(runner.include?('"$ADB" devices -l 2>&1 | redact_stream'),
         "run-cross-platform-network-tests.sh must redact adb devices output before writing CI artifacts")

  assert(!real_workflow.include?("run_device_tests"),
         "network-real-backend.yml release gate must not expose a run_device_tests input")
  assert(!real_workflow.include?("MAVIO_SKIP_DEVICE_TESTS"),
         "network-real-backend.yml release gate must not set MAVIO_SKIP_DEVICE_TESTS")

  assert_parent_secret_cleanup_marker_behavior(runner)
end

def assert_parent_secret_cleanup_marker_behavior(runner)
  functions = [
    "redact_sensitive_text",
    "redact_stream",
    "redact_stream_preserving_secret_cleanup_markers",
    "register_ios_simulator_secret_cleanup",
    "register_android_device_secret_cleanup",
    "collect_phase_secret_cleanup_markers",
    "redact_phase_secret_cleanup_markers",
    "cleanup_registered_ios_simulator_secrets"
  ].map { |function_name| extract_shell_function(runner, function_name) }

  Tempfile.create(["secret-cleanup-markers", ".log"]) do |log|
    log.write(<<~LOG)
      MAVIO_SIMULATOR_SECRET_CLEANUP simulator=SIM-123 file=/tmp/mavio-real-backend-verification-code-1.txt
      MAVIO_SIMULATOR_SECRET_CLEANUP simulator=SIM-123 file=/tmp/mavio-real-backend-verification-code-1.txt
      MAVIO_ANDROID_SECRET_CLEANUP serial=emulator-5554 file=/data/data/com.mavio.androidtest/files/mavio-real-backend-verification-code.txt
      MAVIO_ANDROID_SECRET_CLEANUP serial=emulator-5554 file=/data/data/com.mavio.androidtest/files/mavio-real-backend-verification-code.txt trailing-secret
      non-marker serial emulator-5554
    LOG
    log.close

    Tempfile.create(["secret-cleanup-marker-validation", ".sh"]) do |file|
      body = <<~'BASH'
        #!/usr/bin/env bash
        set -euo pipefail
        registered_ios_simulator_ids=()
        registered_ios_simulator_secret_files=()
        registered_android_device_serials=()
        registered_android_device_secret_files=()
        __FUNCTIONS__
        phase_log="$(mktemp)"
        ANDROID_SERIAL=emulator-5554 redact_stream_preserving_secret_cleanup_markers <"$1" >"$phase_log"
        grep -Fq 'MAVIO_ANDROID_SECRET_CLEANUP serial=emulator-5554 file=/data/data/com.mavio.androidtest/files/mavio-real-backend-verification-code.txt' "$phase_log"
        grep -Fq 'non-marker serial <redacted-device>' "$phase_log"
        grep -Fq 'MAVIO_ANDROID_SECRET_CLEANUP serial=<redacted-device> file=<redacted-file> trailing-secret' "$phase_log"
        collect_phase_secret_cleanup_markers "$phase_log"
        redact_phase_secret_cleanup_markers "$phase_log"
        [[ "${#registered_ios_simulator_ids[@]}" -eq 1 ]]
        [[ "${registered_ios_simulator_ids[0]}" == "SIM-123" ]]
        [[ "${registered_ios_simulator_secret_files[0]}" == "/tmp/mavio-real-backend-verification-code-1.txt" ]]
        [[ "${#registered_android_device_serials[@]}" -eq 1 ]]
        [[ "${registered_android_device_serials[0]}" == "emulator-5554" ]]
        [[ "${registered_android_device_secret_files[0]}" == "/data/data/com.mavio.androidtest/files/mavio-real-backend-verification-code.txt" ]]
        ! grep -Fq 'SIM-123' "$phase_log"
        ! grep -Fq '/tmp/mavio-real-backend-verification-code-1.txt' "$phase_log"
        ! grep -Fq 'emulator-5554' "$phase_log"
        ! grep -Fq '/data/data/com.mavio.androidtest/files/mavio-real-backend-verification-code.txt' "$phase_log"
        grep -Fq 'MAVIO_SIMULATOR_SECRET_CLEANUP registered=true' "$phase_log"
        grep -Fq 'MAVIO_ANDROID_SECRET_CLEANUP registered=true' "$phase_log"
        PHASE_CLEANUP_GRACE_SECONDS=9
        command_log="$(mktemp)"
        run_with_timeout() {
          shift
          printf '%s\n' "$*" >> "$command_log"
        }
        cleanup_registered_ios_simulator_secrets
        grep -Fq 'xcrun simctl spawn SIM-123 launchctl unsetenv MAVIO_RUN_REAL_BACKEND_TESTS' "$command_log"
        grep -Fq 'xcrun simctl spawn SIM-123 launchctl unsetenv MAVIO_REAL_BACKEND_BASE_URL' "$command_log"
        grep -Fq 'xcrun simctl spawn SIM-123 launchctl unsetenv MAVIO_TEST_VERIFICATION_CODE_FILE' "$command_log"
        grep -Fq 'xcrun simctl spawn SIM-123 rm -f /tmp/mavio-real-backend-verification-code-1.txt' "$command_log"
        [[ "${#registered_ios_simulator_ids[@]}" -eq 0 ]]
      BASH
      file.write(body.sub("__FUNCTIONS__", functions.join("\n\n")))
      file.close

      stdout, stderr, status = Open3.capture3("bash", file.path, log.path)
      assert(status.success?, "parent secret cleanup marker behavioral probe failed: #{stdout}\n#{stderr}")
    end
  end
end

def assert_real_backend_secret_file_handoff
  runner = script("Scripts/run-cross-platform-network-tests.sh")
  ios_smoke = extract_shell_function(runner, "ios_cli_smoke")
  android_smoke = extract_shell_function(runner, "android_jvm_smoke")
  ios_xctest = extract_shell_function(runner, "ios_app_xctest")
  android_instrumentation = extract_shell_function(runner, "android_instrumentation")
  run_phase = extract_shell_function(runner, "run_phase")
  ios_runner = script("Scripts/run-real-backend-tests.sh")
  ios_tool = script("Tools/MavioBackendSmoke/Sources/MavioBackendSmoke/main.swift")
  ios_app_tests = script("MavioTests/RealBackendLifecycleTests.swift")
  android_support = if android_repo_available?
                      File.read(
                        File.join(ANDROID_REPO, "mavio-real-backend-test-support/src/main/kotlin/com/mavio/testsupport/RealBackendLifecycle.kt")
                      )
                    end

  assert(runner.include?("MAVIO_TEST_VERIFICATION_CODE_FILE") &&
         runner.include?("MAVIO_REAL_BACKEND_VERIFICATION_CODE_FILE"),
         "run-cross-platform-network-tests.sh must accept verification-code file aliases")
  assert(runner.include?("MAX_VERIFICATION_CODE_FILE_BYTES=64") &&
         runner.include?("read_verification_code_file") &&
         runner.include?("carriage_return_count") &&
         runner.include?("last_byte") &&
         runner.include?("tail -c 1") &&
         !runner.include?('cat "$MAVIO_TEST_VERIFICATION_CODE_FILE"') &&
         !runner.include?('cat "$MAVIO_REAL_BACKEND_VERIFICATION_CODE_FILE"'),
         "run-cross-platform-network-tests.sh must bound verification-code file reads without raw cat and reject CR or embedded LF")
  assert(ios_runner.include?("MAX_VERIFICATION_CODE_FILE_BYTES=64") &&
         ios_runner.include?("read_verification_code_file") &&
         ios_runner.include?("carriage_return_count") &&
         ios_runner.include?("last_byte") &&
         ios_runner.include?("tail -c 1") &&
         !ios_runner.include?('cat "$MAVIO_TEST_VERIFICATION_CODE_FILE"') &&
         !ios_runner.include?('cat "$MAVIO_REAL_BACKEND_VERIFICATION_CODE_FILE"'),
         "run-real-backend-tests.sh must bound verification-code file reads without raw cat and reject CR or embedded LF")
  assert_verification_code_file_reader_behavior("Scripts/run-cross-platform-network-tests.sh")
  assert_verification_code_file_reader_behavior("Scripts/run-real-backend-tests.sh")
  assert(runner.include?("chmod 600 \"$VERIFICATION_CODE_FILE\""),
         "run-cross-platform-network-tests.sh must create a 0600 local verification-code file")
  assert(android_instrumentation.include?("chmod 600 \"$local_secret_file\""),
         "run-cross-platform-network-tests.sh Android instrumentation must chmod its local verification-code file")
  assert(android_instrumentation.include?("umask 077; cat > files/mavio-real-backend-verification-code.txt; chmod 600 files/mavio-real-backend-verification-code.txt"),
         "run-cross-platform-network-tests.sh Android instrumentation must write the device verification-code file with umask 077 and chmod 600")
  assert(runner.include?("unset MAVIO_TEST_VERIFICATION_CODE MAVIO_REAL_BACKEND_VERIFICATION_CODE"),
         "run-cross-platform-network-tests.sh must unset raw verification-code env vars after writing the local secret file")
  assert(runner.include?("unset MAVIO_TEST_VERIFICATION_CODE_FILE MAVIO_REAL_BACKEND_VERIFICATION_CODE_FILE"),
         "run-cross-platform-network-tests.sh must unset inherited verification-code file aliases after writing the local secret file")
  assert(ios_runner.include?("unset MAVIO_TEST_VERIFICATION_CODE MAVIO_REAL_BACKEND_VERIFICATION_CODE") &&
         ios_runner.include?("unset MAVIO_TEST_VERIFICATION_CODE_FILE MAVIO_REAL_BACKEND_VERIFICATION_CODE_FILE"),
         "run-real-backend-tests.sh must scrub inherited verification-code env vars after writing its local secret file")
  assert(ios_runner.include?('timeout_temp_files=("$VERIFICATION_CODE_FILE")') &&
         ios_runner.index('timeout_temp_files=("$VERIFICATION_CODE_FILE")') <
           ios_runner.index('printf "%s" "$VERIFICATION_CODE" >"$VERIFICATION_CODE_FILE"'),
         "run-real-backend-tests.sh must register its local verification-code file for cleanup before writing the secret")
  assert(run_phase.include?("-u MAVIO_TEST_VERIFICATION_CODE") &&
         run_phase.include?("-u MAVIO_REAL_BACKEND_VERIFICATION_CODE") &&
         run_phase.include?("-u MAVIO_TEST_VERIFICATION_CODE_FILE") &&
         run_phase.include?("-u MAVIO_REAL_BACKEND_VERIFICATION_CODE_FILE"),
         "run-cross-platform-network-tests.sh run_phase must scrub inherited verification-code env vars from child phases")
  [ios_smoke, android_smoke].each do |function|
    assert(function.include?("MAVIO_TEST_VERIFICATION_CODE_FILE=\"$VERIFICATION_CODE_FILE\""),
           "CLI/JVM smoke phases must receive only MAVIO_TEST_VERIFICATION_CODE_FILE")
  end
  [ios_smoke, android_smoke, ios_xctest, android_instrumentation].each do |function|
    assert(!function.match?(/MAVIO_(?:TEST|REAL_BACKEND)_VERIFICATION_CODE="\$VERIFICATION_CODE"/),
           "cross-platform child phases must not pass raw verification-code env vars")
    assert(!function.match?(/MAVIO_REAL_BACKEND_VERIFICATION_CODE_FILE="\$(?:VERIFICATION_CODE_FILE|local_secret_file|device_secret_file)"/),
           "cross-platform child phases must not pass the real-backend file alias; use MAVIO_TEST_VERIFICATION_CODE_FILE only")
  end
  assert(!ios_runner.match?(/SIMCTL_CHILD_MAVIO_(?:TEST|REAL_BACKEND)_VERIFICATION_CODE=/),
         "run-real-backend-tests.sh must not expose raw verification code through SIMCTL_CHILD env")
  assert(ios_runner.scan(/launchctl setenv MAVIO_TEST_VERIFICATION_CODE "\$VERIFICATION_CODE"/).length == 1 &&
         ios_runner.include?('launchctl unsetenv MAVIO_TEST_VERIFICATION_CODE'),
         "run-real-backend-tests.sh must set the app-hosted XCTest secret once and remove it during bounded simulator cleanup")
  assert(!ios_runner.match?(/export MAVIO_(?:TEST|REAL_BACKEND)_VERIFICATION_CODE=/),
         "run-real-backend-tests.sh must not export raw verification-code env vars to xcodebuild")
  assert(ios_tool.include?("MAVIO_TEST_VERIFICATION_CODE_FILE") &&
         ios_tool.include?("MAVIO_REAL_BACKEND_VERIFICATION_CODE_FILE"),
         "MavioBackendSmoke must support verification-code file env aliases")
  assert(ios_tool.include?('"https://testing.api.volosophy.ai"') &&
         !ios_tool.include?('"http://testing.api.volosophy.ai"'),
         "MavioBackendSmoke must default to the Volosophy testing HTTPS origin without a port")
  assert(ios_tool.include?("MAVIO_ALLOW_CLEARTEXT_REAL_BACKEND") &&
         ios_tool.include?("Cleartext real backend base URL requires MAVIO_ALLOW_CLEARTEXT_REAL_BACKEND=1"),
         "MavioBackendSmoke must require explicit opt-in for cleartext real-backend base URLs")
  assert(ios_tool.include?("maxVerificationCodeFileBytes") &&
         ios_tool.include?("invalidVerificationCodeFile") &&
         ios_tool.include?("FileHandle(forReadingFrom:") &&
         ios_tool.include?("read(upToCount: Int(maxVerificationCodeFileBytes) + 1)") &&
         !ios_tool.include?("String(contentsOfFile: path") &&
         !ios_tool.include?("String(contentsOf: url"),
         "MavioBackendSmoke must bound verification-code file reads")
  assert(ios_app_tests.include?("maxVerificationCodeFileBytes") &&
         ios_app_tests.include?("invalidVerificationCodeFile") &&
         ios_app_tests.include?("FileHandle(forReadingFrom:") &&
         ios_app_tests.include?("read(upToCount: Int(maxVerificationCodeFileBytes) + 1)") &&
         !ios_app_tests.include?("String(contentsOfFile: path") &&
         !ios_app_tests.include?("String(contentsOf: url"),
         "iOS real-backend XCTest must bound verification-code file reads")
  assert(ios_app_tests.include?("MAVIO_RELEASE_GATE") &&
         ios_app_tests.include?("missingReleaseGateBaseURL") &&
         ios_app_tests.include?("testLoadRequiresExplicitBaseURLInReleaseGateMode") &&
         ios_app_tests.include?("MAVIO_RELEASE_GATE=1 requires MAVIO_TEST_BASE_URL or MAVIO_REAL_BACKEND_BASE_URL"),
         "iOS real-backend XCTest configuration must fail release-gate mode without an explicit base URL")
  assert(ios_app_tests.include?("missingReleaseGateVerificationCode") &&
         ios_app_tests.include?("testLoadReleaseGateRejectsDefaultVerificationCodeFallback") &&
         ios_app_tests.include?("MAVIO_RELEASE_GATE=1 requires an explicit verification code"),
         "iOS real-backend XCTest configuration must fail release-gate mode with default verification-code fallback")
  if android_support
    assert(android_support.include?("MAVIO_TEST_VERIFICATION_CODE_FILE") &&
           android_support.include?("MAVIO_REAL_BACKEND_VERIFICATION_CODE_FILE"),
           "Android real-backend support must support verification-code file env aliases")
    assert(android_support.include?("MaxVerificationCodeFileBytes") &&
           android_support.include?("readVerificationCodeFile") &&
           android_support.include?("readNBytes(MaxVerificationCodeFileBytes + 1)") &&
           !android_support.include?("Files.readString(Path.of(path)).trim()") &&
           !android_support.include?("Files.readString(codePath)"),
           "Android real-backend support must bound verification-code file reads")
  else
    skip_android_repo_assertion("Android real-backend support source checks")
  end
end

def assert_android_real_backend_infra
  unless android_repo_available?
    skip_android_repo_assertion("Android real-backend infra source checks")
    return
  end

  support = File.read(
    File.join(ANDROID_REPO, "mavio-real-backend-test-support/src/main/kotlin/com/mavio/testsupport/RealBackendLifecycle.kt")
  )
  smoke_test = File.read(
    File.join(ANDROID_REPO, "mavio-network/src/test/kotlin/com/mavio/network/RealBackendLifecycleSmokeTest.kt")
  )
  host_gradle = File.read(
    File.join(ANDROID_REPO, "mavio-android-test-host/build.gradle.kts")
  )
  instrumented_test = File.read(
    File.join(ANDROID_REPO, "mavio-android-test-host/src/androidTest/kotlin/com/mavio/androidtest/RealBackendInstrumentedTest.kt")
  )

  assert(support.include?("NonCancellable") && support.include?("withContext(NonCancellable)"),
         "Android real-backend lifecycle cleanup must run under NonCancellable")
  assert(smoke_test.include?("runTest(timeout =") && smoke_test.include?("minutes"),
         "Android JVM real-backend smoke test must use an explicit long runTest timeout")
  assert(instrumented_test.include?("runTest(timeout =") && instrumented_test.include?("minutes"),
         "Android instrumentation real-backend test must use an explicit long runTest timeout")
  assert(host_gradle.include?('environmentValue("MAVIO_REAL_BACKEND_VERIFICATION_CODE_FILE")') &&
         host_gradle.include?('testInstrumentationRunnerArguments["mavioRealBackendVerificationCodeFile"]'),
         "Android test host must forward MAVIO_REAL_BACKEND_VERIFICATION_CODE_FILE to instrumentation")
  assert(instrumented_test.include?('arguments.getString("mavioRealBackendVerificationCodeFile")'),
         "Android instrumentation test must read the real-backend verification-code file alias")
  assert(instrumented_test.include?("RealBackendConfiguration.readVerificationCodeFile") &&
         !instrumented_test.include?("readText()"),
         "Android instrumentation test must use bounded verification-code file reads")
  assert(host_gradle.include?("MAVIO_RELEASE_GATE") &&
         host_gradle.include?("mavioReleaseGate") &&
         host_gradle.include?("MAVIO_RELEASE_GATE=1 requires MAVIO_TEST_BASE_URL or MAVIO_REAL_BACKEND_BASE_URL"),
         "Android test host must fail release-gate instrumentation config without an explicit base URL")
  assert(instrumented_test.include?("mavioReleaseGate") &&
         instrumented_test.include?('arguments.getString("mavioReleaseGate") != "1"') &&
         instrumented_test.include?("MAVIO_RELEASE_GATE=1 requires MAVIO_TEST_BASE_URL or MAVIO_REAL_BACKEND_BASE_URL"),
         "Android instrumentation test must not silently default base URL when mavioReleaseGate=1")
end

def assert_real_backend_runner_has_execution_guards
  ios_runner = script("Scripts/run-real-backend-tests.sh")
  cross_platform_runner = script("Scripts/run-cross-platform-network-tests.sh")
  ios_xctest = extract_shell_function(cross_platform_runner, "ios_app_xctest")
  android_jvm = extract_shell_function(cross_platform_runner, "android_jvm_smoke")
  android_instrumentation = extract_shell_function(cross_platform_runner, "android_instrumentation")

  assert(ios_runner.include?("assert_real_backend_xctest_executed"),
         "run-real-backend-tests.sh must fail if the real-backend XCTest target is skipped or not executed")
  assert(ios_runner.include?("testEmailRegistrationSessionProfileCreditsRefreshAndDeleteLifecycle"),
         "run-real-backend-tests.sh must assert the concrete real-backend XCTest method executed")
  %w[
    RealBackendLifecycleTests
    RealBackendAutoRefreshTests
    RealBackendForcedLogoutReloginTests
    RealBackendSessionUITests
  ].each do |suite|
    assert(ios_runner.include?("-only-testing:\"MavioTests/#{suite}\""),
           "run-real-backend-tests.sh must select required CORE suite #{suite}")
  end
  assert(ios_xctest.include?("Scripts/run-real-backend-tests.sh"),
         "run-cross-platform-network-tests.sh iOS app phase must delegate to the guarded iOS runner")
  assert(cross_platform_runner.include?("assert_junit_test_executed"),
         "run-cross-platform-network-tests.sh must validate Android JUnit XML instead of trusting Gradle success alone")
  assert(android_jvm.include?("--rerun-tasks") &&
         android_jvm.include?('rm -rf "$ANDROID_REPO/mavio-network/build/test-results/test"'),
         "Android JVM real-backend smoke phase must avoid stale JUnit XML")
  assert(android_instrumentation.include?("--rerun-tasks") &&
         android_instrumentation.include?('rm -rf "$ANDROID_REPO/mavio-android-test-host/build/outputs/androidTest-results/connected"'),
         "Android instrumentation phase must avoid stale JUnit XML")
  assert(android_instrumentation.include?("validate_android_gradle_wrapper || {\n    cleanup_android_secret_file\n    set -e\n    return 1\n  }"),
         "Android instrumentation phase must fail fast if wrapper validation fails while set +e is active")
  assert(android_jvm.include?('assert_junit_test_executed "$ANDROID_REPO/mavio-network/build/test-results/test/TEST-*.xml"') &&
         android_jvm.include?('"real backend disposable account lifecycle"') &&
         android_jvm.include?("com.mavio.network.RealBackendLifecycleSmokeTest"),
         "Android JVM real-backend smoke phase must fail if its target test is skipped or missing")
  assert(android_instrumentation.include?('assert_junit_test_executed "$ANDROID_REPO/mavio-android-test-host/build/outputs/androidTest-results/connected/**/*.xml"') &&
         android_instrumentation.include?('"realBackendDisposableAccountLifecycle"') &&
         android_instrumentation.include?("com.mavio.androidtest.RealBackendInstrumentedTest"),
         "Android instrumentation phase must fail if its target test is skipped or missing")
  assert_real_backend_xctest_guard_behavior
  assert_junit_execution_guard_behavior
end

def assert_all_gradle_invocations_are_hardened(path)
  lines = script(path).lines
  lines.each_with_index do |line, index|
    next unless gradle_invocation_line?(line)

    command_block = shell_continuation_block_from_lines(lines, index)
    assert(!gradle_invocation_has_shell_control_operator?(command_block),
           "#{path} Gradle invocation on line #{index + 1} must not be masked or chained with shell control operators")
    assert(!gradle_invocation_has_later_gradle_segment?(command_block),
           "#{path} Gradle invocation on line #{index + 1} must not be followed by another Gradle command in the same shell block")
    command = gradle_invocation_segment(command_block)
    assert(gradle_invocation_has_token?(command, "--no-daemon"),
           "#{path} Gradle invocation on line #{index + 1} must include --no-daemon")
    assert(gradle_invocation_has_strict_dependency_verification?(command),
           "#{path} Gradle invocation on line #{index + 1} must use strict dependency verification")
  end
end

def assert_android_gradle_private_home_cleanup(path, function_name)
  body = extract_shell_function(script(path), function_name)
  assert(body.include?('private_root="$(mktemp -d)"'),
         "#{path} #{function_name} must allocate one private temp root for Android Gradle HOME and GRADLE_USER_HOME")
  assert(body.include?('private_home="$private_root/home"') &&
         body.include?('private_gradle_home="$private_root/gradle-user-home"'),
         "#{path} #{function_name} must place private Gradle homes under the private temp root")
  assert(body.include?("trap 'rm -rf \"$private_root\"' EXIT INT TERM"),
         "#{path} #{function_name} must clean private Gradle homes on subshell exit and interruption")
  assert(body.include?('rm -rf "$private_root"'),
         "#{path} #{function_name} must also clean the private temp root after the Gradle command returns")
end

def gradle_invocation_line?(line)
  effective = line.sub(/#.*$/, "").strip
  return false if effective.match?(/\Arun_android_gradle(?:_with_timeout)?\s*\(\)\s*\{?\z/)
  return false unless effective.include?("./gradlew") ||
                      effective.include?("run_android_gradle")
  return true if effective.match?(/(?:^|[;&|]\s*)\.\/gradlew\b/)
  return true if effective.match?(/(?:^|[;&|]\s*)run_with_timeout\b.*\.\/gradlew\b/)
  return true if effective.match?(/(?:^|[;&|]\s*)run_android_gradle(?:_with_timeout)?\b/)
  return true if effective.match?(/(?:^|[;&|]\s*)env\b.*\.\/gradlew\b/)

  false
end

def effective_shell_lines(lines)
  lines.map { |line| line.sub(/#.*$/, "").strip }
    .reject(&:empty?)
end

def android_gradle_wrapper_recheck_missing_entries(path)
  lines = script(path).lines
  entries = []
  lines.each_with_index do |line, index|
    next unless gradle_invocation_line?(line)

    window = effective_shell_lines(lines[[0, index - 24].max...index]).reverse
    has_recheck = false
    window.each do |candidate|
      break if candidate.match?(/\A(?:fi|done|esac|\})\b/)
      break if candidate.match?(/\A(?:if|for|while|case|function)\b/)

      if candidate == "validate_android_gradle_wrapper" ||
          candidate.start_with?("validate_android_gradle_wrapper ||")
        has_recheck = true
        break
      end
    end
    entries << "#{path}:#{index + 1}" unless has_recheck
  end
  entries
end

def assert_android_gradle_wrapper_rechecked_before_invocations(path)
  entries = android_gradle_wrapper_recheck_missing_entries(path)
  assert(entries.empty?,
         "#{path} Gradle invocation(s) must revalidate Android Gradle wrapper inside the runner before Gradle: #{entries.join(", ")}")
end

def android_gradle_trust_mutation_entries(path)
  entries = []
  script(path).lines.each_with_index do |line, index|
    next if line.strip.start_with?("#")

    effective = line
    normalized = effective.delete("\"'").gsub("${ANDROID_REPO}", "$ANDROID_REPO")
    next if effective.strip.empty?
    next unless ANDROID_GRADLE_TRUST_PATHS.any? do |trust_path|
      normalized.include?("$ANDROID_REPO/#{trust_path}") || normalized.match?(/(?:^|\s|[=>])#{Regexp.escape(trust_path)}(?:\s|$)/)
    end

    mutates = normalized.match?(/(^|\s)(cp|mv|rm|tee|chmod|perl|python3?|ruby|sed|install|rsync)\b/) ||
      normalized.match?(/(^|\s)dd\b.*\bof=/) ||
      effective.include?(">") ||
      effective.include?(">>")
    next unless mutates

    entries << "#{path}:#{index + 1}"
  end
  entries
end

def assert_no_android_gradle_trust_file_mutation(path)
  entries = android_gradle_trust_mutation_entries(path)
  assert(entries.empty?,
         "#{path} must not mutate Android Gradle wrapper, dependency metadata, or lockfiles: #{entries.join(", ")}")
end

def assert_ios_package_coverage_fails_closed
  body = script("Scripts/run-network-coverage.sh")
  package_phase = extract_shell_function(body, "phase_ios_package_coverage")
  assert(body.include?("MAVIO_IOS_PACKAGE_COVERAGE_MIN_PERCENT"),
         "run-network-coverage.sh must define a SwiftPM package coverage minimum")
  assert(body.include?("MAVIO_IOS_PACKAGE_CRITICAL_COVERAGE_MIN_PERCENT") &&
         body.include?("MAVIO_IOS_PACKAGE_CRITICAL_COVERAGE_PATTERNS"),
         "run-network-coverage.sh must define SwiftPM package critical coverage policy")
  assert(body.include?("enforce_ios_package_coverage_threshold"),
         "run-network-coverage.sh must fail closed on SwiftPM package coverage")
  assert(body.include?("enforce_ios_package_critical_coverage_threshold"),
         "run-network-coverage.sh must fail closed on SwiftPM package critical coverage")
  assert(body.include?('match?(%r{(?:^|/)Tests/})'),
         "run-network-coverage.sh iOS package coverage must exclude package Tests from the source coverage threshold")
  assert(body.include?('match?(%r{(?:^|/)\\.build/})') &&
         body.include?('match?(%r{(?:^|/)MavioNetworkPackageTests\\.derived/})'),
         "run-network-coverage.sh iOS package coverage must exclude SwiftPM generated test runner files")
  assert(package_phase.include?("--show-codecov-path") && package_phase.include?("cp \"$coverage_report_json\""),
         "run-network-coverage.sh must use SwiftPM's generated codecov report for package line coverage")
  assert(package_phase.include?("enforce_ios_package_coverage_threshold"),
         "run-network-coverage.sh iOS package coverage phase must enforce its minimum")
  assert(package_phase.include?("enforce_ios_package_critical_coverage_threshold"),
         "run-network-coverage.sh iOS package coverage phase must enforce critical file minimums")

  G2A_PROFILES.each do |profile|
    profile_name = profile.fetch(:name)
    profile_env = profile.fetch(:env)
    Dir.mktmpdir("ios-package-coverage-fixture-binding") do |tmpdir|
      runner = write_g2a_runner_fixture(
        body,
        runner_name: "run-network-coverage.sh",
        override: "",
        tmpdir: tmpdir,
        label: "iOS package coverage fixture binding [#{profile_name}]"
      )
      bin_dir = File.join(tmpdir, "bin")
      FileUtils.mkdir_p(bin_dir)
      fixture_log = File.join(tmpdir, "coverage-fixture-env.log")
      coverage_report = File.join(tmpdir, "package-coverage.json")
      File.write(
        coverage_report,
        JSON.generate(
          "data" => [
            {
              "files" => [
                "Auth/G2AFixture.swift",
                "Core/RequestEpochFencing.swift",
                "Core/NetworkClient.swift",
                "Core/NetworkClient+EndpointPipeline.swift",
                "Core/EndpointPipeline.swift",
                "Core/AuthRetryHandler.swift",
                "Session/NetworkSession.swift",
                "Session/URLSessionSafetyDelegates.swift",
                "Session/UploadProgressReporter.swift"
              ].map do |relative_path|
                {
                  "filename" => "/tmp/Packages/MavioNetwork/Sources/MavioNetwork/#{relative_path}",
                  "summary" => { "lines" => { "covered" => 1, "count" => 1 } }
                }
              end
            }
          ]
        )
      )
      write_g2a_executable(File.join(bin_dir, "swift"), <<~'BASH')
        #!/usr/bin/env bash
        set -euo pipefail
        printf '%s\n' "${MAVIO_NETWORK_CONTRACT_FIXTURES:-}" >> "$G2A_FIXTURE_ENV_LOG"
        if [[ " $* " == *" --show-codecov-path "* ]]; then
          printf '%s\n' "$G2A_PACKAGE_COVERAGE_REPORT"
        fi
      BASH

      spoofed_fixture_root = "/tmp/spoofed-fixtures"
      fixture_env = profile_env.merge(
        "PATH" => "#{bin_dir}:#{G2A_SYSTEM_PATH}",
        "MAVIO_NETWORK_CONTRACT_FIXTURES" => spoofed_fixture_root,
        "G2A_FIXTURE_ENV_LOG" => fixture_log,
        "G2A_PACKAGE_COVERAGE_REPORT" => coverage_report,
        "MAVIO_IOS_PACKAGE_COVERAGE_MIN_PERCENT" => "0",
        "MAVIO_IOS_PACKAGE_CRITICAL_COVERAGE_MIN_PERCENT" => "0",
        "MAVIO_IOS_PACKAGE_CRITICAL_COVERAGE_PATTERNS" => "Packages/MavioNetwork/Sources/MavioNetwork/Auth/G2AFixture.swift"
      )
      stdout, stderr, status = run_g2a_phase(
        runner,
        "phase_ios_package_coverage",
        tmpdir: tmpdir,
        env: fixture_env
      )
      same_shell_stdout, same_shell_stderr, same_shell_status = run_g2a_phase_in_calling_shell(
        runner,
        "phase_ios_package_coverage",
        spoofed_fixture_root: spoofed_fixture_root,
        tmpdir: tmpdir,
        env: fixture_env
      )
      with_g2a_failure_stage(:behavior) do
        assert(status.success?,
               "iOS package coverage fixture phase [#{profile_name}] failed: #{stdout}\n#{stderr}")
        assert(same_shell_status.success?,
               "iOS package coverage phase [#{profile_name}] did not restore its calling-shell fixture environment: #{same_shell_stdout}\n#{same_shell_stderr}")
        fixture_values = File.readlines(fixture_log, chomp: true)
        expected_fixture_root = File.join(File.realpath(File.dirname(File.dirname(runner))), "NetworkContractFixtures")
        assert(fixture_values.length == 4 && fixture_values.all? { |value| value == expected_fixture_root },
               "iOS package coverage phase [#{profile_name}] SwiftPM coverage and codecov subprocesses must use canonical fixtures: #{fixture_values.inspect}")
      end
    end
  end

  Tempfile.create(["ios-package-coverage", ".json"]) do |json|
    json.write(
      JSON.generate(
        "data" => [
          {
            "files" => [
              {
                "filename" => "/tmp/Packages/MavioNetwork/Sources/MavioNetwork/Core/EndpointPipeline.swift",
                "summary" => { "lines" => { "covered" => 8, "count" => 10 } }
              },
              {
                "filename" => "/tmp/Packages/MavioNetwork/Tests/MavioNetworkTests/FakeHighCoverageTests.swift",
                "summary" => { "lines" => { "covered" => 10_000, "count" => 10_000 } }
              }
            ]
          }
        ]
      )
    )
    json.flush

    _stdout, _stderr, status = Open3.capture3(
      "bash",
      File.join(ROOT, "Scripts/run-network-coverage.sh"),
      "__enforce_ios_package_coverage_threshold",
      json.path,
      "90.0"
    )
    assert(!status.success?, "iOS package coverage accepted high test coverage masking low source coverage")
  end

  Tempfile.create(["ios-package-critical-coverage", ".json"]) do |json|
    json.write(
      JSON.generate(
        "data" => [
          {
            "files" => [
              {
                "filename" => "/tmp/Packages/MavioNetwork/Sources/MavioNetwork/Auth/TokenRefreshCoordinator.swift",
                "summary" => { "lines" => { "covered" => 90, "count" => 100 } }
              },
              {
                "filename" => "/tmp/Packages/MavioNetwork/Sources/MavioNetwork/Core/NetworkClient.swift",
                "summary" => { "lines" => { "covered" => 9, "count" => 10 } }
              },
              {
                "filename" => "/tmp/Packages/MavioNetwork/Sources/MavioNetwork/Core/NetworkClient+EndpointPipeline.swift",
                "summary" => { "lines" => { "covered" => 9, "count" => 10 } }
              },
              {
                "filename" => "/tmp/Packages/MavioNetwork/Sources/MavioNetwork/Core/EndpointPipeline.swift",
                "summary" => { "lines" => { "covered" => 9, "count" => 10 } }
              },
              {
                "filename" => "/tmp/Packages/MavioNetwork/Sources/MavioNetwork/Core/AuthRetryHandler.swift",
                "summary" => { "lines" => { "covered" => 9, "count" => 10 } }
              },
              {
                "filename" => "/tmp/Packages/MavioNetwork/Sources/MavioNetwork/Session/NetworkSession.swift",
                "summary" => { "lines" => { "covered" => 9, "count" => 10 } }
              },
              {
                "filename" => "/tmp/Packages/MavioNetwork/Sources/MavioNetwork/Session/URLSessionSafetyDelegates.swift",
                "summary" => { "lines" => { "covered" => 9, "count" => 10 } }
              },
              {
                "filename" => "/tmp/Packages/MavioNetwork/Sources/MavioNetwork/Session/UploadProgressReporter.swift",
                "summary" => { "lines" => { "covered" => 9, "count" => 10 } }
              }
            ]
          }
        ]
      )
    )
    json.flush

    patterns = "Packages/MavioNetwork/Sources/MavioNetwork/Auth/:Packages/MavioNetwork/Sources/MavioNetwork/Core/NetworkClient.swift:Packages/MavioNetwork/Sources/MavioNetwork/Core/NetworkClient+EndpointPipeline.swift:Packages/MavioNetwork/Sources/MavioNetwork/Core/EndpointPipeline.swift:Packages/MavioNetwork/Sources/MavioNetwork/Core/AuthRetryHandler.swift:Packages/MavioNetwork/Sources/MavioNetwork/Session/NetworkSession.swift:Packages/MavioNetwork/Sources/MavioNetwork/Session/URLSessionSafetyDelegates.swift:Packages/MavioNetwork/Sources/MavioNetwork/Session/UploadProgressReporter.swift"
    _stdout, stderr, status = Open3.capture3(
      "bash",
      File.join(ROOT, "Scripts/run-network-coverage.sh"),
      "__enforce_ios_package_critical_coverage_threshold",
      json.path,
      "80.0",
      patterns
    )
    assert(status.success?, "iOS package critical coverage passing probe failed: #{stderr}")
  end

  Tempfile.create(["ios-package-critical-coverage-low", ".json"]) do |json|
    json.write(
      JSON.generate(
        "data" => [
          {
            "files" => [
              {
                "filename" => "/tmp/Packages/MavioNetwork/Sources/MavioNetwork/Core/EndpointPipeline.swift",
                "summary" => { "lines" => { "covered" => 1, "count" => 10 } }
              }
            ]
          }
        ]
      )
    )
    json.flush

    _stdout, _stderr, status = Open3.capture3(
      "bash",
      File.join(ROOT, "Scripts/run-network-coverage.sh"),
      "__enforce_ios_package_critical_coverage_threshold",
      json.path,
      "80.0",
      "Packages/MavioNetwork/Sources/MavioNetwork/Core/EndpointPipeline.swift"
    )
    assert(!status.success?, "iOS package critical coverage accepted a low-coverage critical file")
  end

  Dir.mktmpdir("ios-package-critical-coverage-source") do |repo_root|
    expected_file = File.join(repo_root, "Packages/MavioNetwork/Sources/MavioNetwork/Core/NetworkClient.swift")
    FileUtils.mkdir_p(File.dirname(expected_file))
    File.write(expected_file, "")
    Tempfile.create(["ios-package-critical-coverage-missing-file", ".json"]) do |json|
      json.write(
        JSON.generate(
          "data" => [
            {
              "files" => [
                {
                  "filename" => File.join(repo_root, "Packages/MavioNetwork/Sources/MavioNetwork/Core/EndpointPipeline.swift"),
                  "summary" => { "lines" => { "covered" => 9, "count" => 10 } }
                }
              ]
            }
          ]
        )
      )
      json.flush

      _stdout, _stderr, status = Open3.capture3(
        "bash",
        File.join(ROOT, "Scripts/run-network-coverage.sh"),
        "__enforce_ios_package_critical_coverage_threshold",
        json.path,
        "80.0",
        "Packages/MavioNetwork/Sources/MavioNetwork/Core/NetworkClient.swift",
        repo_root
      )
      assert(!status.success?, "iOS package critical coverage accepted a missing repo-root critical file")
    end
  end
end

def write_ios_app_coverage_json(file, files)
  file.write(
    JSON.generate(
      "targets" => [
        {
          "name" => "Mavio.app",
          "lineCoverage" => 0.9,
          "coveredLines" => 90,
          "executableLines" => 100,
          "files" => files
        }
      ]
    )
  )
  file.flush
end

def run_ios_app_critical_coverage_probe(files, minimum = "80.0", repo_root = nil)
  Tempfile.create(["ios-app-critical-coverage", ".json"]) do |json|
    write_ios_app_coverage_json(json, files)
    args = [
      "bash",
      File.join(ROOT, "Scripts/run-network-coverage.sh"),
      "__enforce_ios_app_critical_coverage_threshold",
      json.path,
	      "Mavio.app",
	      minimum,
	      "Mavio/Networking/:Mavio/Requests/:Mavio/App/ContentView.swift:Mavio/Domain/UserCore.swift"
	    ]
    args << repo_root if repo_root
    Open3.capture3(*args)
  end
end

def assert_ios_app_critical_coverage_guard_behavior
  body = script("Scripts/run-network-coverage.sh")
  assert(body.include?("ruby -rjson -rpathname -e"),
         "run-network-coverage.sh critical coverage checker must require pathname before using Pathname")

	  passing_files = [
	    { "path" => "/tmp/source/Mavio/Networking/AppNetworkEnvironmentProvider.swift", "lineCoverage" => 0.9, "coveredLines" => 9, "executableLines" => 10 },
	    { "path" => "/tmp/source/Mavio/Requests/ProfileRequest.swift", "lineCoverage" => 0.85, "coveredLines" => 17, "executableLines" => 20 },
	    { "path" => "/tmp/source/Mavio/App/ContentView.swift", "lineCoverage" => 0.9, "coveredLines" => 9, "executableLines" => 10 },
	    { "path" => "/tmp/source/Mavio/Domain/UserCore.swift", "lineCoverage" => 0.9, "coveredLines" => 9, "executableLines" => 10 }
	  ]
  _stdout, stderr, status = run_ios_app_critical_coverage_probe(passing_files)
  assert(status.success?, "iOS app critical coverage passing probe failed: #{stderr}")

  Dir.mktmpdir("ios-app-critical-coverage-source") do |repo_root|
	    networking_file = File.join(repo_root, "Mavio/Networking/AppNetworkEnvironmentProvider.swift")
	    request_file = File.join(repo_root, "Mavio/Requests/ProfileRequest.swift")
	    content_view_file = File.join(repo_root, "Mavio/App/ContentView.swift")
	    user_core_file = File.join(repo_root, "Mavio/Domain/UserCore.swift")
	    FileUtils.mkdir_p(File.dirname(networking_file))
	    FileUtils.mkdir_p(File.dirname(request_file))
	    FileUtils.mkdir_p(File.dirname(content_view_file))
	    FileUtils.mkdir_p(File.dirname(user_core_file))
	    File.write(networking_file, "")
	    File.write(request_file, "")
	    File.write(content_view_file, "")
	    File.write(user_core_file, "")
	    real_xccov_shape_files = [
	      { "path" => networking_file, "name" => "AppNetworkEnvironmentProvider.swift", "lineCoverage" => 0.9, "coveredLines" => 9, "executableLines" => 10 },
	      { "path" => request_file, "name" => "ProfileRequest.swift", "lineCoverage" => 0.85, "coveredLines" => 17, "executableLines" => 20 },
	      { "path" => content_view_file, "name" => "ContentView.swift", "lineCoverage" => 0.9, "coveredLines" => 9, "executableLines" => 10 },
	      { "path" => user_core_file, "name" => "UserCore.swift", "lineCoverage" => 0.9, "coveredLines" => 9, "executableLines" => 10 }
	    ]
    _stdout, stderr, status = run_ios_app_critical_coverage_probe(real_xccov_shape_files, "80.0", repo_root)
    assert(status.success?, "iOS app critical coverage must accept real xccov path+name shape: #{stderr}")
  end

	  missing_request_files = [
	    { "path" => "/tmp/source/Mavio/Networking/AppNetworkEnvironmentProvider.swift", "lineCoverage" => 0.9, "coveredLines" => 9, "executableLines" => 10 },
	    { "path" => "/tmp/source/Mavio/App/ContentView.swift", "lineCoverage" => 0.9, "coveredLines" => 9, "executableLines" => 10 },
	    { "path" => "/tmp/source/Mavio/Domain/UserCore.swift", "lineCoverage" => 0.9, "coveredLines" => 9, "executableLines" => 10 }
	  ]
  _stdout, _stderr, status = run_ios_app_critical_coverage_probe(missing_request_files)
  assert(!status.success?, "iOS app critical coverage accepted missing Mavio/Requests coverage")

	  zero_line_files = [
	    { "path" => "/tmp/source/Mavio/Networking/AppNetworkEnvironmentProvider.swift", "lineCoverage" => 0.9, "coveredLines" => 9, "executableLines" => 10 },
	    { "path" => "/tmp/source/Mavio/Requests/ProfileRequest.swift", "lineCoverage" => 1.0, "coveredLines" => 0, "executableLines" => 0 },
	    { "path" => "/tmp/source/Mavio/App/ContentView.swift", "lineCoverage" => 0.9, "coveredLines" => 9, "executableLines" => 10 },
	    { "path" => "/tmp/source/Mavio/Domain/UserCore.swift", "lineCoverage" => 0.9, "coveredLines" => 9, "executableLines" => 10 }
	  ]
  _stdout, _stderr, status = run_ios_app_critical_coverage_probe(zero_line_files)
  assert(!status.success?, "iOS app critical coverage accepted zero-executable-line critical files")

	  low_coverage_files = [
	    { "path" => "/tmp/source/Mavio/Networking/AppNetworkEnvironmentProvider.swift", "lineCoverage" => 0.9, "coveredLines" => 9, "executableLines" => 10 },
	    { "path" => "/tmp/source/Mavio/Requests/ProfileRequest.swift", "lineCoverage" => 0.25, "coveredLines" => 5, "executableLines" => 20 },
	    { "path" => "/tmp/source/Mavio/App/ContentView.swift", "lineCoverage" => 0.9, "coveredLines" => 9, "executableLines" => 10 },
	    { "path" => "/tmp/source/Mavio/Domain/UserCore.swift", "lineCoverage" => 0.9, "coveredLines" => 9, "executableLines" => 10 }
	  ]
  _stdout, _stderr, status = run_ios_app_critical_coverage_probe(low_coverage_files)
  assert(!status.success?, "iOS app critical coverage accepted below-threshold critical files")

	  masked_low_file = [
	    { "path" => "/tmp/source/Mavio/Networking/AppNetworkEnvironmentProvider.swift", "lineCoverage" => 1.0, "coveredLines" => 100, "executableLines" => 100 },
	    { "path" => "/tmp/source/Mavio/Networking/AuthRefreshClient.swift", "lineCoverage" => 0.0, "coveredLines" => 0, "executableLines" => 10 },
	    { "path" => "/tmp/source/Mavio/Requests/ProfileRequest.swift", "lineCoverage" => 0.85, "coveredLines" => 17, "executableLines" => 20 },
	    { "path" => "/tmp/source/Mavio/App/ContentView.swift", "lineCoverage" => 0.9, "coveredLines" => 9, "executableLines" => 10 },
	    { "path" => "/tmp/source/Mavio/Domain/UserCore.swift", "lineCoverage" => 0.9, "coveredLines" => 9, "executableLines" => 10 }
	  ]
  _stdout, _stderr, status = run_ios_app_critical_coverage_probe(masked_low_file)
  assert(!status.success?, "iOS app critical coverage accepted a low-coverage critical file masked by a sibling file")

	  spoofed_path_files = [
	    { "path" => "/tmp/source/NotMavio/Networking/FakeCovered.swift", "lineCoverage" => 1.0, "coveredLines" => 100, "executableLines" => 100 },
	    { "path" => "/tmp/source/Mavio/Requests/ProfileRequest.swift", "lineCoverage" => 0.85, "coveredLines" => 17, "executableLines" => 20 },
	    { "path" => "/tmp/source/Mavio/App/ContentView.swift", "lineCoverage" => 0.9, "coveredLines" => 9, "executableLines" => 10 },
	    { "path" => "/tmp/source/Mavio/Domain/UserCore.swift", "lineCoverage" => 0.9, "coveredLines" => 9, "executableLines" => 10 }
	  ]
  _stdout, _stderr, status = run_ios_app_critical_coverage_probe(spoofed_path_files)
  assert(!status.success?, "iOS app critical coverage accepted a spoofed NotMavio/Networking path")
end

def assert_real_backend_docs_do_not_inline_verification_code
  body = script("docs/network-real-backend-testing.md")
  assert(!body.match?(/MAVIO_TEST_VERIFICATION_CODE=037941\s+(?:\\\s*)?Scripts\/run-cross-platform-network-tests\.sh/),
         "network-real-backend-testing.md must not show inline verification-code command examples")
  assert(body.include?("read -rsp"),
         "network-real-backend-testing.md must prefer prompt/export examples for verification codes")
end

def assert_backend_plan_credentials_are_runtime_only
  interactive_plan = script("docs/superpowers/plans/2026-06-26-cross-platform-single-inflight-testing.md")
  expected_interactive_lines = [
    'read -rp "Test username: " MAVIO_TEST_USERNAME',
    'read -rsp "Test password: " MAVIO_TEST_PASSWORD; printf "\\n"',
    "export MAVIO_TEST_USERNAME MAVIO_TEST_PASSWORD"
  ]
  assert(expected_interactive_lines.all? { |line| interactive_plan.lines.map(&:chomp).include?(line) },
         "cross-platform testing plan must obtain backend credentials interactively at runtime")
  assert(!interactive_plan.match?(/^\s*(?:export\s+)?MAVIO_(?:TEST|REAL_BACKEND)_(?:USERNAME|PASSWORD)\s*(?:\+=|=)/),
         "cross-platform testing plan must not assign backend credential literals")

  contract_plan = script("docs/superpowers/plans/2026-07-01-mavio-backend-0-4-2-contract-sync.md")
  basic_auth_lines = contract_plan.lines.select { |line| line.start_with?("curl ") && line.include?(" -u ") }
  runtime_basic_auth = '-u "${MAVIO_TEST_USERNAME}:${MAVIO_TEST_PASSWORD}"'
  assert(basic_auth_lines.length == 3 && basic_auth_lines.all? { |line| line.include?(runtime_basic_auth) },
         "backend contract probe examples must read Basic Auth credentials from runtime variables")
end

def assert_debug_info_plist_has_no_insecure_transport_exception
  body = script("Mavio/Info-Debug.plist")
  assert(!body.include?("NSExceptionDomains") && !body.include?("NSExceptionAllowsInsecureHTTPLoads"),
         "Info-Debug.plist must not retain insecure App Transport Security exceptions for HTTPS testing")
end

APP_NETWORK_VOLOSOPHY_BASE_URL_EXPRESSION =
  'isDebugBuild ? "https://testing.api.volosophy.ai" : "https://api.volosophy.ai"'.freeze
APP_NETWORK_IS_DEBUG_BUILD_CONDITION = "#if DEBUG\ntrue\n#else\nfalse\n#endif".freeze

VOLOSOPHY_OPENAPI_OPERATION_MATRIX = [
  ["POST", "/sessions"],
  ["GET", "/sessions"],
  ["DELETE", "/sessions/current"],
  ["POST", "/sessions/current/refresh"],
  ["DELETE", "/sessions/{id}"],
  ["GET", "/users/me"],
  ["PATCH", "/users/me"],
  ["DELETE", "/users/me"],
  ["PUT", "/users/me/avatar"],
  ["GET", "/users/me/credits"],
  ["GET", "/users/me/credits/notices"],
  ["POST", "/users/me/credits/notices/read"],
  ["POST", "/users/me/invite/redeem"],
  ["PUT", "/users/me/email"],
  ["POST", "/users/me/email/bind"],
  ["PUT", "/users/me/password"],
  ["POST", "/users/password/reset"],
  ["POST", "/verifications"]
].freeze

def swift_source_without_comments(source)
  result = +""
  index = 0
  state = :code
  block_depth = 0

  while index < source.length
    character = source[index]
    pair = source[index, 2]
    triple = source[index, 3]

    case state
    when :code
      if triple == '"""'
        result << triple
        index += 2
        state = :multiline_string
      elsif character == '"'
        result << character
        state = :string
      elsif pair == "//"
        result << "  "
        index += 1
        state = :line_comment
      elsif pair == "/*"
        result << "  "
        index += 1
        block_depth = 1
        state = :block_comment
      else
        result << character
      end
    when :string
      result << character
      if character == "\\" && index + 1 < source.length
        result << source[index + 1]
        index += 1
      elsif character == '"'
        state = :code
      end
    when :multiline_string
      if triple == '"""'
        result << triple
        index += 2
        state = :code
      else
        result << (character == "\n" ? "\n" : " ")
      end
    when :line_comment
      if character == "\n"
        result << character
        state = :code
      else
        result << " "
      end
    when :block_comment
      if pair == "/*"
        result << "  "
        index += 1
        block_depth += 1
      elsif pair == "*/"
        result << "  "
        index += 1
        block_depth -= 1
        state = :code if block_depth.zero?
      else
        result << (character == "\n" ? "\n" : " ")
      end
    end

    index += 1
  end

  result
end

def assert_app_network_environment_uses_volosophy_origins(source)
  uncommented_source = swift_source_without_comments(source)
  base_url_property = uncommented_source.match(/private static var baseURLString: String \{\n(?<expression>[^\n]+)\n    \}/)
  assert(base_url_property, "AppNetworkEnvironmentProvider must declare baseURLString as a one-expression build configuration")
  assert(base_url_property[:expression].strip == APP_NETWORK_VOLOSOPHY_BASE_URL_EXPRESSION,
         "AppNetworkEnvironmentProvider must map DEBUG/testing to https://testing.api.volosophy.ai and Release/production to https://api.volosophy.ai without ports")
  debug_property = uncommented_source.match(/private static var isDebugBuild: Bool \{\n(?<condition>.*?)^    \}/m)
  assert(debug_property, "AppNetworkEnvironmentProvider must declare isDebugBuild as a compile-time build configuration")
  normalized_condition = debug_property[:condition].lines.map(&:strip).reject(&:empty?).join("\n")
  assert(normalized_condition == APP_NETWORK_IS_DEBUG_BUILD_CONDITION,
         "AppNetworkEnvironmentProvider must map #if DEBUG to true and #else to false")
end

def assert_app_network_environment_validator_mutations
  source = script("Mavio/Networking/AppNetworkEnvironmentProvider.swift")
  mutations = {
    "swapped Volosophy origins" => source.sub(
      APP_NETWORK_VOLOSOPHY_BASE_URL_EXPRESSION,
      'isDebugBuild ? "https://api.volosophy.ai" : "https://testing.api.volosophy.ai"'
    ),
    "testing origin port" => source.sub(
      "https://testing.api.volosophy.ai",
      "https://testing.api.volosophy.ai:9000"
    ),
    "production origin port" => source.sub(
      "https://api.volosophy.ai\"",
      "https://api.volosophy.ai:443\""
    ),
    "Release condition true" => source.sub(
      "#else\n        false",
      "#else\n        true"
    ),
    "block-comment decoy with broken Release condition" => source.sub(
      "#else\n        false",
      "#else\n        true"
    ).prepend(<<~SWIFT)
      /* canonical decoy https://example.invalid//not-a-comment
      private static var baseURLString: String {
          #{APP_NETWORK_VOLOSOPHY_BASE_URL_EXPRESSION}
      }
      /* nested comment */
      private static var isDebugBuild: Bool {
          #if DEBUG
          true
          #else
          false
          #endif
      }
      */
    SWIFT,
    "multiline-string decoy with broken Release condition" => source.sub(
      "#else\n        false",
      "#else\n        true"
    ).prepend(<<~SWIFT)
      #"""
      private static var baseURLString: String {
          #{APP_NETWORK_VOLOSOPHY_BASE_URL_EXPRESSION}
          }
      private static var isDebugBuild: Bool {
          #if DEBUG
          true
          #else
          false
          #endif
          }
      """#
    SWIFT
  }

  mutations.each do |label, mutated_source|
    assert(mutated_source != source, "#{label} mutation must change AppNetworkEnvironmentProvider source")
    assert_g2a_failure(:volosophy_environment, label) do
      with_g2a_failure_stage(:volosophy_environment) do
        assert_app_network_environment_uses_volosophy_origins(mutated_source)
      end
    end
  end

  assert_app_network_environment_uses_volosophy_origins(source)
end

def markdown_fence_close?(line, fence)
  line.match?(Regexp.new("\\A {0,3}#{Regexp.escape(fence.fetch(:character))}{#{fence.fetch(:length)},}[ \\t]*(?:\\n)?\\z"))
end

def visible_markdown_lines(body)
  in_fence = nil
  in_html_comment = false

  body.lines.map do |line|
    if in_fence
      in_fence = nil if markdown_fence_close?(line, in_fence)
      next "\n"
    end

    visible_line = +""
    index = 0
    while index < line.length
      if in_html_comment
        comment_end = line.index("-->", index)
        if comment_end
          index = comment_end + 3
          in_html_comment = false
        else
          index = line.length
        end
      else
        comment_start = line.index("<!--", index)
        if comment_start
          visible_line << line[index...comment_start]
          index = comment_start + 4
          in_html_comment = true
        else
          visible_line << line[index..]
          break
        end
      end
    end
    visible_line << "\n" if line.end_with?("\n") && !visible_line.end_with?("\n")

    fence = visible_line.match(/\A {0,3}(?<marker>`{3,}|~{3,})[^\n]*(?:\n)?\z/)
    if fence
      in_fence = { character: fence[:marker][0], length: fence[:marker].length }
      "\n"
    else
      visible_line
    end
  end
end

def exact_markdown_line?(line, expected)
  line == expected || line == "#{expected}\n"
end

def documented_volosophy_openapi_operation_matrix(body)
  lines = visible_markdown_lines(body)
  headings = lines.each_index.select { |index| exact_markdown_line?(lines[index], "The 15-path surface is:") }
  assert(headings.length == 1,
         "network-real-backend-testing.md must contain exactly one The 15-path surface is: section")
  table_start = headings.first + 1
  assert(exact_markdown_line?(lines.fetch(table_start, ""), ""),
         "The 15-path surface is: heading must be followed by a blank line")
  assert(exact_markdown_line?(lines.fetch(table_start + 1, ""), "| Path | Methods |"),
         "The 15-path surface is: section must use the exact table header")
  assert(exact_markdown_line?(lines.fetch(table_start + 2, ""), "| --- | --- |"),
         "The 15-path surface is: section must use the exact table divider")

  visible_rows = []
  cursor = table_start + 3
  while cursor < lines.length && !exact_markdown_line?(lines[cursor], "")
    visible_rows << lines[cursor]
    cursor += 1
  end
  assert(!visible_rows.empty?, "The 15-path surface is: section must contain a visible Markdown table block")

  visible_rows.flat_map do |line|
    match = line.match(/\A\| `(?<path>\/[^`]+)` \| (?<methods>`[A-Z]+`(?:, `[A-Z]+`)*) \|\n?\z/)
    assert(match, "The 15-path surface is: table contains a malformed operation row: #{line.strip.inspect}")
    match[:methods].scan(/[A-Z]+/).map { |method| [method, match[:path]] }
  end
end

def assert_volosophy_openapi_contract_documentation(body)
  expected_fragments = [
    "https://testing.api.volosophy.ai",
    "https://api.volosophy.ai",
    "OpenAPI `0.5.1`",
    "89ff6097296bcd9b548871e669d09f9be599781b21bb6c313df1cf25c47505d7",
    "/users/me/avatar",
    "/users/me/credits/notices",
    "/users/me/credits/notices/read",
    "Scalar credentials are runtime-only secrets"
  ]
  assert(expected_fragments.all? { |fragment| body.include?(fragment) },
         "network-real-backend-testing.md must record the Volosophy OpenAPI 0.5.1 contract")
  operation_matrix = documented_volosophy_openapi_operation_matrix(body)
  assert(operation_matrix.length == 18,
         "network-real-backend-testing.md must document exactly 18 Volosophy OpenAPI operations")
  assert(operation_matrix == VOLOSOPHY_OPENAPI_OPERATION_MATRIX,
         "network-real-backend-testing.md must document the exact OpenAPI 0.5.1 method+path operation matrix")
  assert(operation_matrix.map(&:last).uniq.length == 15,
         "network-real-backend-testing.md must document exactly 15 Volosophy OpenAPI paths")
  assert(!body.include?("/users/me/credits/today"),
         "network-real-backend-testing.md must not document the retired today-credits endpoint")
end

def assert_volosophy_openapi_documentation_validator_mutation
  body = script("docs/network-real-backend-testing.md")
  matrix_block = body[/The 15-path surface is:\n\n\| Path \| Methods \|\n\| --- \| --- \|\n(?:\|.*\n)+/]
  assert(matrix_block, "OpenAPI matrix decoy mutation must find the canonical visible table block")
  broken_visible_matrix = body.sub(
    "The 15-path surface is:",
    "Broken 15-path surface:"
  ).sub(
    "| `/sessions` | `POST`, `GET` |",
    "| `/sessions` | `POST` |"
  )
  mutations = {
    "missing GET /sessions operation" => body.sub("| `/sessions` | `POST`, `GET` |", "| `/sessions` | `POST` |"),
    "malformed OpenAPI operation row" => body.sub("| `/sessions` | `POST`, `GET` |", "| /sessions | `POST`, `GET` |"),
    "extra unknown OpenAPI operation row" => body.sub(
      "| `/verifications` | `POST` |",
      "| `/verifications` | `POST` |\n| `/unknown` | `GET` |"
    ),
    "canonical OpenAPI matrix decoy elsewhere" => "#{body}\n#{matrix_block}",
    "fenced canonical matrix masking broken visible matrix" => "#{broken_visible_matrix}\n```markdown\n#{matrix_block}\n```\n",
    "tilde-fenced canonical matrix masking broken visible matrix" => "#{broken_visible_matrix}\n~~~markdown\n#{matrix_block}\n~~~\n",
    "HTML-comment canonical matrix masking broken visible matrix" => "#{broken_visible_matrix}\n<!--\n#{matrix_block}\n-->\n"
  }

  mutations.each do |label, mutated_body|
    assert(mutated_body != body, "#{label} mutation must change network-real-backend-testing.md")
    assert_g2a_failure(:volosophy_openapi_documentation, label) do
      with_g2a_failure_stage(:volosophy_openapi_documentation) do
        assert_volosophy_openapi_contract_documentation(mutated_body)
      end
    end
  end

  assert_volosophy_openapi_contract_documentation(body)
end

def assert_current_review_docs_do_not_use_mutable_pin_vars
  [
    "docs/network-review/README.md",
    "docs/network-review/2026-06-28-missing-test-checklist.md",
    "docs/network-review/2026-06-28-three-round-network-review.md"
  ].each do |path|
    body = script(path)
    assert(!body.match?(/\bMAVIO_(?:ANDROID|IOS)_REF\b/),
           "#{path} must describe source-controlled cross-repo pin files, not mutable MAVIO_*_REF variables")
  end
end

def codeowners_owner_token?(token)
  token == "@LeoQingit"
end

def codeowners_pattern_matches?(pattern, path)
  normalized_pattern = pattern.delete_prefix("/")
  normalized_path = path.delete_prefix("/")
  return true if normalized_pattern == normalized_path

  if normalized_pattern.end_with?("/**")
    prefix = normalized_pattern.delete_suffix("/**")
    return normalized_path == prefix || normalized_path.start_with?("#{prefix}/")
  end

  regex = "\\A" + Regexp.escape(normalized_pattern)
    .gsub("\\*\\*", ".*")
    .gsub("\\*", "[^/]*") + "\\z"
  normalized_path.match?(Regexp.new(regex))
end

def parsed_codeowners_rules(body)
  body.lines.each_with_object([]) do |line, rules|
    stripped = line.sub(/#.*/, "").strip
    next if stripped.empty? || stripped.start_with?("#")

    tokens = stripped.split(/\s+/)
    path = tokens.shift
    rules << [path, tokens.any? { |token| codeowners_owner_token?(token) }]
  end
end

def codeowners_paths_with_trusted_effective_owners(body, required_paths)
  rules = parsed_codeowners_rules(body)
  required_paths.each_with_object(Set.new) do |path, trusted_paths|
    effective_rule = rules.reverse.find { |pattern, _trusted| codeowners_pattern_matches?(pattern, path) }
    trusted_paths.add(path) if effective_rule&.last
  end
end

def assert_network_ci_codeowners_guard_behavior
  body = <<~CODEOWNERS
    # .github/workflows/** @CommentedOwner
    .github/CODEOWNERS @LeoQingit
    .github/workflows/** # ownerless spoof
    Scripts/** @LeoQingit
    Scripts/run-network-unit-tests.sh security@example.com
    Scripts/run-network-coverage.sh @TypoOwner
    Scripts/run-cross-platform-network-tests.sh # @LeoQingit
    Scripts/run-real-backend-tests.sh @TypoOwner
  CODEOWNERS
  required_paths = [
    ".github/CODEOWNERS",
    ".github/workflows/**",
    "Scripts/run-network-unit-tests.sh",
    "Scripts/run-network-coverage.sh",
    "Scripts/run-cross-platform-network-tests.sh",
    "Scripts/run-real-backend-tests.sh"
  ]
  paths = codeowners_paths_with_trusted_effective_owners(body, required_paths)

  assert(paths.include?(".github/CODEOWNERS"),
         "CODEOWNERS parser must accept the trusted repository owner token")
  assert(!paths.include?("Scripts/run-network-unit-tests.sh"),
         "CODEOWNERS parser must reject email owner tokens for trust-root rules")
  assert(!paths.include?("Scripts/run-network-coverage.sh"),
         "CODEOWNERS parser must reject unknown owner-looking tokens for trust-root rules")
  assert(!paths.include?("Scripts/run-cross-platform-network-tests.sh"),
         "CODEOWNERS parser must reject trusted owner tokens inside inline comments")
  assert(!paths.include?(".github/workflows/**"),
         "CODEOWNERS parser must reject commented or ownerless trust-root rules")
  assert(!paths.include?("Scripts/run-real-backend-tests.sh"),
         "CODEOWNERS parser must reject later untrusted owner overrides")
end

def assert_network_ci_codeowners_guard
  required_paths = [
    ".github/CODEOWNERS",
    ".github/workflows/**",
    ".github/network-ci/**",
    "Mavio.xcodeproj/**",
    "Mavio/App/AppSessionViewState.swift",
    "Mavio/App/ContentView.swift",
    "Mavio/Domain/UserCore.swift",
    "Mavio/Networking/**",
    "Mavio/Requests/**",
    "NetworkContractFixtures/**",
    "NetworkContractFixtures.sha256",
    "Packages/MavioNetwork",
    ".gitmodules",
    "Scripts/validate-network-ci-config.rb",
    "Scripts/run-network-unit-tests.sh",
    "Scripts/run-network-coverage.sh",
    "Scripts/run-cross-platform-network-tests.sh",
    "Scripts/run-real-backend-tests.sh",
    "Scripts/verify-branch-protection.sh",
    "Scripts/verify-branch-protection-tests.sh",
    "Tools/MavioBackendSmoke"
  ]
  rules = codeowners_paths_with_trusted_effective_owners(script(".github/CODEOWNERS"), required_paths)
  required_paths.each do |path|
    assert(rules.include?(path), ".github/CODEOWNERS must cover network CI trust root #{path}")
  end
end

def checkout_step(steps, name)
  steps.find { |step| step["name"] == name }
end

def step_index(steps, name)
  steps.index { |step| step["name"] == name }
end

def assert_recursive_checkout(step, message)
  assert(step, message)
  assert(step.dig("with", "submodules") == "recursive",
         "#{message} must fetch submodules recursively")
end

def normalized_run_command(run)
  run.lines
    .map { |line| line.sub(/(?:^|\s)#.*$/, "").strip }
    .reject(&:empty?)
    .join(" ")
    .gsub(/\\\s+/, " ")
end

def assert_required_run_gate(step, workflow_name, step_name, expected_command = nil, expected_shell: "/bin/sh -e {0}")
  assert(step, "#{workflow_name} must include #{step_name}")
  assert(step.key?("run"), "#{workflow_name} #{step_name} must be a run step")
  assert(!step.key?("if"), "#{workflow_name} #{step_name} must not be conditionally skipped")
  assert(!step.key?("continue-on-error"), "#{workflow_name} #{step_name} must fail the job on errors")
  assert(step["shell"] == expected_shell,
         "#{workflow_name} #{step_name} must use hardened shell #{expected_shell.inspect}, got #{step["shell"].inspect}")
  return unless expected_command

  command = normalized_run_command(step.fetch("run").to_s)
  expected = normalized_run_command(expected_command.to_s)
  assert(command == expected,
         "#{workflow_name} #{step_name} must run #{expected}, got #{command.inspect}")
end

def assert_android_ref_pin_step(step, workflow_name, context)
  assert_required_run_gate(
    step,
    workflow_name,
    "#{context} Android ref pin",
    ANDROID_REF_PIN_RUN_COMMAND
  )
  assert(step["id"] == "android_pin",
         "#{workflow_name} #{context} Android ref pin step must expose android_pin outputs")
  assert(!step.key?("working-directory"),
         "#{workflow_name} #{context} Android ref pin step must run from the workspace root")
  assert(step.fetch("env", {}).empty?,
         "#{workflow_name} #{context} Android ref pin step must not accept custom environment")
end

def assert_only_allowed_run_steps(steps, workflow_name, job_name, allowed_names)
  unexpected = steps
    .select { |step| step.is_a?(Hash) && step.key?("run") }
    .map { |step| step.fetch("name", "unnamed step").to_s }
    .reject { |name| allowed_names.include?(name) }
  assert(
    unexpected.empty?,
    "#{workflow_name} job #{job_name} must not include unreviewed run steps: #{unexpected.join(", ")}"
  )
end

def uses_step_entries(steps, workflow_name, job_name, allowed_action_slugs_by_name)
  seen = Hash.new(0)
  entries = []
  steps.each do |step|
    next unless step.is_a?(Hash) && step.key?("uses")

    name = step.fetch("name", "unnamed step").to_s
    uses = step.fetch("uses").to_s
    action_slug = uses.split("@", 2).first
    expected_slug = allowed_action_slugs_by_name[name]
    if expected_slug.nil?
      entries << "job #{job_name} step #{name} uses unreviewed action #{uses}"
      next
    end
    seen[name] += 1
    unless action_slug == expected_slug
      entries << "job #{job_name} step #{name} uses #{action_slug}, expected #{expected_slug}"
    end
  end

  allowed_action_slugs_by_name.each_key do |name|
    next if seen[name] == 1

    entries << "job #{job_name} step #{name} expected exactly once, found #{seen[name]}"
  end
  entries.map { |entry| "#{workflow_name} #{entry}" }
end

def assert_only_allowed_uses_steps(steps, workflow_name, job_name, allowed_action_slugs_by_name)
  entries = uses_step_entries(steps, workflow_name, job_name, allowed_action_slugs_by_name)
  assert(
    entries.empty?,
    "#{workflow_name} job #{job_name} must not include unreviewed uses steps: #{entries.join(", ")}"
  )
end

def job_needs?(job, dependency)
  needs = job.fetch("needs", [])
  needs == dependency || Array(needs).include?(dependency)
end

def shell_continuation_block(body, start_token)
  lines = body.lines
  start_index = lines.index { |line| line.include?(start_token) }
  assert(start_index, "missing shell command #{start_token}")

  shell_continuation_block_from_lines(lines, start_index)
end

def shell_continuation_block_from_lines(lines, start_index)
  block = []
  index = start_index
  while index < lines.length
    line = lines[index]
    block << line

    unless line.rstrip.end_with?("\\")
      if line.match?(/\|\|\s*\{\s*$/)
        index += 1
        while index < lines.length
          block << lines[index]
          break if lines[index].match?(/^\s*\}\s*$/)
          index += 1
        end
      end
      break
    end

    index += 1
  end
  block.join
end

def gradle_invocation_segment(command)
  command.split(/\s*(?:;|&&|\|\|)\s*/, 2).first.to_s.strip
end

def gradle_invocation_has_later_gradle_segment?(command)
  command.split(/\s*(?:;|&&|\|\|)\s*/)[1..].to_a.any? do |segment|
    segment.include?("./gradlew") || segment.include?("run_android_gradle")
  end
end

def gradle_invocation_has_shell_control_operator?(command)
  return true if command.match?(/&&|;/) || command.match?(/(?<!\|)\|(?!\|)/)

  failure_handler = command.split(/\|\|/, 2)[1]
  return false unless failure_handler

  return true unless failure_handler.match?(/\A\s*\{(?:.|\n)*\}\s*\z/m)

  handler_body = failure_handler
    .sub(/\A\s*\{\s*/m, "")
    .sub(/\s*\}\s*\z/m, "")
  effective_lines = handler_body.lines
    .map { |line| line.sub(/#.*$/, "").strip }
    .reject(&:empty?)
  effective_lines.last !~ /\A(?:return|exit)\s+1\z/
end

def gradle_invocation_tokens(command)
  Shellwords.split(gradle_invocation_segment(command))
rescue ArgumentError
  []
end

def gradle_invocation_has_strict_dependency_verification?(command)
  tokens = gradle_invocation_tokens(command)
  tokens.each_cons(2).any? { |name, value| name == "--dependency-verification" && value == "strict" } ||
    tokens.include?("--dependency-verification=strict")
end

def gradle_invocation_has_token?(command, token)
  gradle_invocation_tokens(command).include?(token)
end

def line_index(body, token)
  body.lines.index { |line| line.include?(token) }
end

def assert_android_coverage_runner_invokes_app_gate
  android_phase = extract_shell_function(script("Scripts/run-network-coverage.sh"), "phase_android_reports")
  gradle_invocation = gradle_invocation_segment(shell_continuation_block(android_phase, "run_android_gradle"))
  set_plus_e_index = line_index(android_phase, "set +e")
  gradle_invocation_index = line_index(android_phase, "run_android_gradle")
  gradle_status_index = line_index(android_phase, 'gradle_status="$?"')
  set_minus_e_index = line_index(android_phase, "set -e")
  first_artifact_copy_index = line_index(android_phase, "copy_if_exists")
  return_status_index = line_index(android_phase, 'return "$gradle_status"')

  assert(gradle_invocation_has_token?(gradle_invocation, ":mavio-app-networking:check"),
         "run-network-coverage.sh Android coverage phase must run mavio-app-networking check so required-test, critical-target, and Jacoco gates execute")
  assert(!gradle_invocation_has_token?(gradle_invocation, ":mavio-app-networking:test"),
         "run-network-coverage.sh Android coverage phase must not bypass mavio-app-networking check with test-only execution")
  assert(gradle_invocation_has_token?(gradle_invocation, "--no-daemon") &&
         gradle_invocation_has_strict_dependency_verification?(gradle_invocation),
         "run-network-coverage.sh Android coverage phase Gradle invocation must stay hardened")
  assert(set_plus_e_index && gradle_invocation_index && gradle_status_index &&
         set_minus_e_index && first_artifact_copy_index && return_status_index &&
         set_plus_e_index < gradle_invocation_index &&
         gradle_invocation_index < gradle_status_index &&
         gradle_status_index < first_artifact_copy_index &&
         gradle_status_index < set_minus_e_index &&
         set_minus_e_index < first_artifact_copy_index &&
         first_artifact_copy_index < return_status_index,
         "run-network-coverage.sh Android coverage phase must preserve Gradle failure status after copying artifacts")
end

def assert_gradle_invocation_segment_behavior
  spoofed = './gradlew --no-daemon :mavio-network:check :mavio-app-networking:check; echo "--dependency-verification strict"'
  segment = gradle_invocation_segment(spoofed)
  assert(segment == "./gradlew --no-daemon :mavio-network:check :mavio-app-networking:check",
         "Gradle invocation segment must ignore later shell commands")
  assert(!gradle_invocation_has_strict_dependency_verification?(spoofed),
         "Gradle invocation tokens must not accept strict flags from later shell text")
  assert(!gradle_invocation_has_later_gradle_segment?(spoofed),
         "Gradle invocation extra-segment guard must allow non-Gradle cleanup/logging segments")

  property_spoof = './gradlew --no-daemon -Pnote="--dependency-verification strict" :mavio-network:check :mavio-app-networking:check'
  assert(!gradle_invocation_has_strict_dependency_verification?(property_spoof),
         "Gradle invocation tokens must not accept strict flags embedded in another argument")

  second_gradle = './gradlew --no-daemon --dependency-verification strict :mavio-network:check :mavio-app-networking:check; ./gradlew :mavio-app-networking:test'
  assert(gradle_invocation_has_later_gradle_segment?(second_gradle),
         "Gradle invocation extra-segment guard must detect later Gradle commands")
  masked = './gradlew --no-daemon --dependency-verification strict :mavio-network:check :mavio-app-networking:check || true'
  assert(gradle_invocation_has_shell_control_operator?(masked),
         "Gradle invocation shell control guard must detect failure masking")

  fail_fast_cleanup = "./gradlew --no-daemon --dependency-verification strict :mavio-network:check || {\n  cleanup_android_secret_file\n  return 1\n}"
  assert(!gradle_invocation_has_shell_control_operator?(fail_fast_cleanup),
         "Gradle invocation shell control guard must allow fail-fast cleanup handlers")

  masked_cleanup = "./gradlew --no-daemon --dependency-verification strict :mavio-network:check || {\n  cleanup_android_secret_file\n  return 1 || true\n}"
  assert(gradle_invocation_has_shell_control_operator?(masked_cleanup),
         "Gradle invocation shell control guard must reject masked cleanup handlers")

  comment_spoof_cleanup = "./gradlew --no-daemon --dependency-verification strict :mavio-network:check || {\n  # return 1\n  true\n}"
  assert(gradle_invocation_has_shell_control_operator?(comment_spoof_cleanup),
         "Gradle invocation shell control guard must reject comment-spoofed cleanup handlers")
end

def assert_android_gradle_runner_hardening_behavior
  missing_recheck = <<~'BASH'
    phase_android() {
      cd "$ANDROID_REPO"
      ./gradlew --no-daemon --dependency-verification strict :mavio-network:check
    }
  BASH
  Tempfile.create(["android-runner-hardening", ".sh"]) do |file|
    file.write(missing_recheck)
    file.close
    entries = android_gradle_wrapper_recheck_missing_entries(file.path)
    assert(entries.any?, "runner hardening probe accepted missing wrapper recheck")
  end

  unreachable_recheck = <<~'BASH'
    phase_android() {
      cd "$ANDROID_REPO"
      if false; then
        validate_android_gradle_wrapper
      fi
      ./gradlew --no-daemon --dependency-verification strict :mavio-network:check
    }
  BASH
  Tempfile.create(["android-runner-unreachable-recheck", ".sh"]) do |file|
    file.write(unreachable_recheck)
    file.close
    entries = android_gradle_wrapper_recheck_missing_entries(file.path)
    assert(entries.any?, "runner hardening probe accepted unreachable wrapper recheck")
  end

  printf_chained_gradle = <<~'BASH'
    phase_android() {
      cd "$ANDROID_REPO"
      validate_android_gradle_wrapper
      printf '%s\n' starting; ./gradlew :mavio-network:check
    }
  BASH
  Tempfile.create(["android-runner-printf-gradle", ".sh"]) do |file|
    file.write(printf_chained_gradle)
    file.close
    entries = android_gradle_wrapper_recheck_missing_entries(file.path)
    command_block = shell_continuation_block_from_lines(script(file.path).lines, 3)
    assert(gradle_invocation_line?(script(file.path).lines.fetch(3)),
           "runner hardening probe must scan same-line printf plus Gradle")
    assert(entries.empty?, "runner hardening probe must recognize same-line printf plus Gradle as a Gradle invocation")
    assert(gradle_invocation_has_shell_control_operator?(command_block),
           "runner hardening probe must reject same-line printf plus weak Gradle invocation")
    assert(exits_with_status?(1) { assert_all_gradle_invocations_are_hardened(file.path) },
           "runner hardening probe must fail through the complete Gradle hardening scan")
  end

  mutating_runner = <<~'BASH'
    phase_android() {
      cd "$ANDROID_REPO"
      printf '%s\\n' '#!/bin/sh' 'exit 0' > "$ANDROID_REPO/gradlew"
      validate_android_gradle_wrapper
      ./gradlew --no-daemon --dependency-verification strict :mavio-network:check
    }
  BASH
  Tempfile.create(["android-runner-mutation", ".sh"]) do |file|
    file.write(mutating_runner)
    file.close
    entries = android_gradle_trust_mutation_entries(file.path)
    assert(entries.any?, "runner hardening probe must reject Android Gradle trust file mutation")
  end

  brace_mutating_runner = <<~'BASH'
    phase_android() {
      cd "$ANDROID_REPO"
      install ./replacement "${ANDROID_REPO}/gradle/wrapper/gradle-wrapper.jar"
      validate_android_gradle_wrapper
      ./gradlew --no-daemon --dependency-verification strict :mavio-network:check
    }
  BASH
  Tempfile.create(["android-runner-brace-mutation", ".sh"]) do |file|
    file.write(brace_mutating_runner)
    file.close
    entries = android_gradle_trust_mutation_entries(file.path)
    assert(entries.any?, "runner hardening probe must reject braced Android Gradle trust file mutation")
  end
end

def collect_workflow_uses(value, refs = [])
  case value
  when Hash
    value.each do |key, nested|
      refs << nested if key == "uses" && nested.is_a?(String)
      collect_workflow_uses(nested, refs)
    end
  when Array
    value.each { |nested| collect_workflow_uses(nested, refs) }
  end
  refs
end

def assert_immutable_action_refs(workflow_config, path)
  collect_workflow_uses(workflow_config).each do |uses|
    next if uses.start_with?("./")

    assert(uses.match?(/@[0-9a-fA-F]{40}\z/),
           "#{path} action ref must be pinned to a full SHA: #{uses}")
  end
end

begin
  assert_ios_required_test_registry_mirrors
  assert_required_test_registry_mutation_behavior
  assert_ios_app_xctest_guard_behavior
  assert_ios_package_swift_test_guard_behavior
  assert_ios_app_coverage_xctest_guard_behavior
rescue G2AValidationFailure => failure
  assert(false, "G2-A #{failure.stage} failure: #{failure.message}")
end
assert_pinned_ref_file(".github/network-ci/android-ref.txt", ".github/network-ci/android-ref.txt")
assert_pinned_ref_resolves_when_repo_exists(
  ".github/network-ci/android-ref.txt",
  ".github/network-ci/android-ref.txt",
  ANDROID_REPO,
  "mavio_android"
)
assert_repo_head_matches_pinned_ref(
  ".github/network-ci/android-ref.txt",
  ".github/network-ci/android-ref.txt",
  ANDROID_REPO,
  "mavio_android"
)

unit_workflow_body = script(".github/workflows/network-unit.yml")
real_backend_workflow_body = script(".github/workflows/network-real-backend.yml")
assert(!unit_workflow_body.include?("vars.MAVIO_ANDROID_REF"),
       "network-unit.yml must use .github/network-ci/android-ref.txt instead of mutable vars.MAVIO_ANDROID_REF")
assert(!real_backend_workflow_body.include?("vars.MAVIO_ANDROID_REF"),
       "network-real-backend.yml must use .github/network-ci/android-ref.txt instead of mutable vars.MAVIO_ANDROID_REF")
assert(!unit_workflow_body.include?("vars.MAVIO_ANDROID_REPOSITORY"),
       "network-unit.yml must pin Android repository identity in source control")
assert(!real_backend_workflow_body.include?("vars.MAVIO_ANDROID_REPOSITORY"),
       "network-real-backend.yml must pin Android repository identity in source control")
assert(unit_workflow_body.include?('ref_bytes="$(wc -c < "$android_ref_file" | tr -d ') &&
       !unit_workflow_body.include?('${ref_bytes//[[:space:]]/}') &&
       unit_workflow_body.include?('android_ref="$(cat "$android_ref_file")') &&
       unit_workflow_body.include?('[ "$ref_bytes" != "40" ] && [ "$ref_bytes" != "41" ]') &&
       unit_workflow_body.include?('${android_ref##*[!0-9a-fA-F]*}'),
       "network-unit.yml must validate the Android ref pin as a whole file with POSIX-safe byte counting")
assert(real_backend_workflow_body.include?('ref_bytes="$(wc -c < "$android_ref_file" | tr -d ') &&
       !real_backend_workflow_body.include?('${ref_bytes//[[:space:]]/}') &&
       real_backend_workflow_body.include?('android_ref="$(cat "$android_ref_file")') &&
       real_backend_workflow_body.include?('[ "$ref_bytes" != "40" ] && [ "$ref_bytes" != "41" ]') &&
       real_backend_workflow_body.include?('${android_ref##*[!0-9a-fA-F]*}'),
       "network-real-backend.yml must validate the Android ref pin as a whole file with POSIX-safe byte counting")
assert_current_review_docs_do_not_use_mutable_pin_vars
assert_network_ci_codeowners_guard_behavior
assert_network_ci_codeowners_guard

unit = workflow(".github/workflows/network-unit.yml")
real_backend = workflow(".github/workflows/network-real-backend.yml")
assert_no_forbidden_ios_coverage_env(unit, "network-unit.yml")
assert_no_forbidden_ios_coverage_env(real_backend, "network-real-backend.yml")
assert_no_network_contract_fixture_env_override(unit, "network-unit.yml")
assert_no_network_contract_fixture_env_override(real_backend, "network-real-backend.yml")
assert_no_persistent_env_mutation(unit, "network-unit.yml")
assert_no_persistent_env_mutation(real_backend, "network-real-backend.yml")
assert_no_conditional_required_jobs(unit, "network-unit.yml", %w[ci-config ios-unit ios-coverage android-unit])
assert_no_validator_android_repo_override(unit, "network-unit.yml")
assert_no_validator_android_repo_override(real_backend, "network-real-backend.yml")
assert_immutable_action_refs(unit, "network-unit.yml")
assert_immutable_action_refs(real_backend, "network-real-backend.yml")
branch_protection_script = script("Scripts/verify-branch-protection.sh")
assert(branch_protection_script.include?('github_actions_app_id="15368"'),
       "verify-branch-protection.sh must bind required checks to the GitHub Actions app source")
assert(branch_protection_script.include?("requires_github_actions_check"),
       "verify-branch-protection.sh must reject required checks from any-source or non-Actions sources")
assert(branch_protection_script.include?('verify_repo "LeoQingit/MavioNetworkAndroid"'),
       "verify-branch-protection.sh must verify the standalone Android network repository")
assert(
  branch_protection_script.include?('gh api "repos/${repo}/rulesets" --paginate') &&
    branch_protection_script.include?('gh api "repos/${repo}/rulesets/${id}" --jq') &&
    branch_protection_script.include?('detail["target"] == "branch" && detail["enforcement"] == "active"'),
  "verify-branch-protection.sh must read ruleset summaries then require active branch ruleset details"
)
required_branch_contexts = shell_array_values(branch_protection_script, "ios_required_contexts") +
  shell_array_values(branch_protection_script, "android_required_contexts") +
  shell_array_values(branch_protection_script, "android_network_required_contexts")
forbidden_branch_contexts = shell_array_values(branch_protection_script, "ios_forbidden_contexts")
manual_only_contexts = [
  unit,
  real_backend
].reject { |workflow_config| workflow_runs_on_pull_request?(workflow_config) }
  .flat_map { |workflow_config| workflow_job_names(workflow_config) }
assert(
  (required_branch_contexts & manual_only_contexts).empty?,
  "verify-branch-protection.sh must not require workflow_dispatch-only jobs as PR required checks"
)
assert((forbidden_branch_contexts & manual_only_contexts) == manual_only_contexts,
       "verify-branch-protection.sh must forbid workflow_dispatch-only jobs from remote required checks")
assert(branch_protection_script.include?("must not require manual-only check"),
       "verify-branch-protection.sh must fail when remote branch protection requires a manual-only check")
unit_triggers = unit["on"] || unit[true]
unit_pull_request = unit_triggers.fetch("pull_request")
assert(!unit_pull_request.is_a?(Hash) || !unit_pull_request.key?("paths"),
       "network-unit.yml pull_request trigger must not use paths when its jobs are required checks")
ci_config_job = fetch_path(unit, "jobs", "ci-config")
assert(!ci_config_job.key?("needs"),
       "network-unit.yml ci-config job must not depend on platform jobs")
%w[ci-config ios-unit ios-coverage android-unit].each do |job_name|
  job = fetch_path(unit, "jobs", job_name)
  timeout_minutes = job["timeout-minutes"]
  assert(timeout_minutes.is_a?(Integer) && timeout_minutes.positive?,
         "network-unit.yml #{job_name} job must set a positive timeout-minutes")
end
%w[ios-unit ios-coverage android-unit].each do |job_name|
  job = fetch_path(unit, "jobs", job_name)
  assert(job_needs?(job, "ci-config"),
         "network-unit.yml #{job_name} job must depend on ci-config")
end
ci_config_steps = fetch_path(unit, "jobs", "ci-config", "steps")
ci_config_ios_checkout = checkout_step(ci_config_steps, "Checkout iOS repo")
ci_config_android_validation = checkout_step(ci_config_steps, "Read Android ref pin")
ci_config_android_checkout = checkout_step(ci_config_steps, "Checkout Android repo")
ci_config_network_validation = checkout_step(ci_config_steps, "Validate network CI configuration")
ci_config_branch_protection_tests = checkout_step(ci_config_steps, "Run branch protection verifier probes")
ci_config_branch_protection = ci_config_steps.find { |step| step["name"] == "Verify remote branch protection" }
ci_config_android_validation_index = step_index(ci_config_steps, "Read Android ref pin")
ci_config_android_checkout_index = step_index(ci_config_steps, "Checkout Android repo")
ci_config_network_validation_index = step_index(ci_config_steps, "Validate network CI configuration")
ci_config_branch_protection_tests_index = step_index(ci_config_steps, "Run branch protection verifier probes")
ci_config_branch_protection_index = step_index(ci_config_steps, "Verify remote branch protection")
assert(ci_config_branch_protection,
       "network-unit.yml ci-config job must run remote branch-protection verification")
assert(fetch_path(ci_config_branch_protection, "env", "GH_TOKEN") == "${{ secrets.MAVIO_BRANCH_PROTECTION_READ_TOKEN }}",
       "network-unit.yml branch-protection verification must use MAVIO_BRANCH_PROTECTION_READ_TOKEN through GH_TOKEN")
branch_protection_run = ci_config_branch_protection.fetch("run")
expected_branch_protection_run = <<~SH.strip
  if [ -z "${GH_TOKEN:-}" ]; then
    echo "::error title=Missing branch protection verifier token::Set MAVIO_BRANCH_PROTECTION_READ_TOKEN so the required ci-config gate can verify remote branch protection."
    exit 1
  fi
  Scripts/verify-branch-protection.sh
SH
assert(branch_protection_run.strip == expected_branch_protection_run,
       "network-unit.yml branch-protection step must fail closed without credentials and run exactly Scripts/verify-branch-protection.sh")
assert(!ci_config_branch_protection.key?("if"),
       "network-unit.yml Verify remote branch protection must not be conditionally skipped at the step level")
assert(!ci_config_branch_protection.key?("continue-on-error"),
       "network-unit.yml Verify remote branch protection must fail the job when the verifier runs and fails")
assert(ci_config_branch_protection["shell"] == "/bin/sh -e {0}",
       "network-unit.yml Verify remote branch protection must use /bin/sh -e {0}")
unit_ios_steps = fetch_path(unit, "jobs", "ios-unit", "steps")
unit_coverage_steps = fetch_path(unit, "jobs", "ios-coverage", "steps")
unit_ios_checkout = checkout_step(unit_ios_steps, "Checkout iOS repo")
unit_ios_run = checkout_step(unit_ios_steps, "Run iOS network unit tests")
unit_coverage_checkout = checkout_step(unit_coverage_steps, "Checkout iOS repo")
unit_coverage_run = checkout_step(unit_coverage_steps, "Collect iOS network coverage")
android_steps = fetch_path(unit, "jobs", "android-unit", "steps")
unit_validation = checkout_step(android_steps, "Read Android ref pin")
unit_checkout = checkout_step(android_steps, "Checkout Android repo")
unit_run = checkout_step(android_steps, "Run Android JVM network tests")
unit_wrapper_validation = checkout_step(android_steps, "Validate Android Gradle wrapper")
unit_dependency_validation = checkout_step(android_steps, "Validate Android dependency verification")
unit_validation_index = step_index(android_steps, "Read Android ref pin")
unit_checkout_index = step_index(android_steps, "Checkout Android repo")
unit_wrapper_validation_index = step_index(android_steps, "Validate Android Gradle wrapper")
unit_dependency_validation_index = step_index(android_steps, "Validate Android dependency verification")
unit_run_index = step_index(android_steps, "Run Android JVM network tests")

assert_only_allowed_run_steps(
  ci_config_steps,
  "network-unit.yml",
  "ci-config",
  [
    "Read Android ref pin",
    "Validate network CI configuration",
    "Run branch protection verifier probes",
    "Verify remote branch protection"
  ]
)
assert_only_allowed_run_steps(
  unit_ios_steps,
  "network-unit.yml",
  "ios-unit",
  ["Run iOS network unit tests"]
)
assert_only_allowed_run_steps(
  unit_coverage_steps,
  "network-unit.yml",
  "ios-coverage",
  ["Collect iOS network coverage"]
)
assert_only_allowed_run_steps(
  android_steps,
  "network-unit.yml",
  "android-unit",
  [
    "Read Android ref pin",
    "Validate Android Gradle wrapper",
    "Validate Android dependency verification",
    "Run Android JVM network tests"
  ]
)
assert_only_allowed_uses_steps(
  ci_config_steps,
  "network-unit.yml",
  "ci-config",
  {
    "Checkout iOS repo" => "actions/checkout",
    "Checkout Android repo" => "actions/checkout"
  }
)
assert_only_allowed_uses_steps(
  unit_ios_steps,
  "network-unit.yml",
  "ios-unit",
  {
    "Checkout iOS repo" => "actions/checkout",
    "Upload logs" => "actions/upload-artifact"
  }
)
assert_only_allowed_uses_steps(
  unit_coverage_steps,
  "network-unit.yml",
  "ios-coverage",
  {
    "Checkout iOS repo" => "actions/checkout",
    "Upload coverage artifacts" => "actions/upload-artifact"
  }
)
assert_only_allowed_uses_steps(
  android_steps,
  "network-unit.yml",
  "android-unit",
  {
    "Checkout iOS scripts" => "actions/checkout",
    "Checkout Android repo" => "actions/checkout",
    "Set up JDK 17" => "actions/setup-java",
    "Upload logs" => "actions/upload-artifact"
  }
)

assert_recursive_checkout(ci_config_ios_checkout, "network-unit.yml ci-config iOS checkout")
assert(ci_config_ios_checkout.dig("with", "path") == "mavio_ios",
       "network-unit.yml ci-config iOS checkout must use path mavio_ios so Android can be checked out as a sibling")
assert(ci_config_android_validation, "network-unit.yml ci-config must read the source-controlled Android ref pin")
assert(ci_config_android_checkout, "network-unit.yml ci-config must checkout the Android repo before running the validator")
assert(ci_config_android_validation_index && ci_config_android_checkout_index &&
       ci_config_android_validation_index < ci_config_android_checkout_index,
       "network-unit.yml ci-config must read the Android ref pin before checkout")
assert(ci_config_android_checkout_index && ci_config_network_validation_index &&
       ci_config_android_checkout_index < ci_config_network_validation_index,
       "network-unit.yml ci-config must checkout Android before validate-network-ci-config.rb")
assert(ci_config_network_validation_index && ci_config_branch_protection_index &&
       ci_config_network_validation_index < ci_config_branch_protection_index,
       "network-unit.yml ci-config must validate source configuration before remote branch protection")
assert(ci_config_android_checkout.dig("with", "path") == "mavio_android",
       "network-unit.yml ci-config Android checkout must use path mavio_android")
assert_android_ref_pin_step(ci_config_android_validation, "network-unit.yml", "ci-config")
assert(ci_config_android_checkout.dig("with", "ref") == "${{ steps.android_pin.outputs.android_ref }}",
       "network-unit.yml ci-config Android checkout must use the source-controlled Android ref pin")
assert(ci_config_android_checkout.dig("with", "repository") == ANDROID_CI_REPOSITORY,
       "network-unit.yml ci-config Android checkout must use the source-controlled Android repository")
assert(ci_config_android_checkout.dig("with", "submodules") == "recursive",
       "network-unit.yml ci-config Android checkout must fetch submodules recursively")
assert(!ci_config_android_checkout.key?("if"),
       "network-unit.yml ci-config Android checkout must not be conditionally skipped")
assert(ci_config_network_validation.dig("working-directory") == "mavio_ios",
       "network-unit.yml ci-config validator must run from mavio_ios")
assert_required_run_gate(
  ci_config_network_validation,
  "network-unit.yml",
  "Validate network CI configuration",
  'env -i HOME="$HOME" PATH="/usr/bin:/bin:/usr/sbin:/sbin" /usr/bin/ruby --disable=gems Scripts/validate-network-ci-config.rb'
)
assert(ci_config_branch_protection_tests,
       "network-unit.yml ci-config job must run mocked branch-protection verifier probes")
assert_required_run_gate(
  ci_config_branch_protection_tests,
  "network-unit.yml",
  "Run branch protection verifier probes",
  "bash Scripts/verify-branch-protection-tests.sh"
)
assert(ci_config_branch_protection_tests_index && ci_config_branch_protection_index &&
       ci_config_branch_protection_tests_index < ci_config_branch_protection_index,
       "network-unit.yml ci-config must run branch-protection probes before remote branch protection verification")
assert_recursive_checkout(unit_ios_checkout, "network-unit.yml iOS unit checkout")
assert_required_run_gate(
  unit_ios_run,
  "network-unit.yml",
  "Run iOS network unit tests",
  "Scripts/run-network-unit-tests.sh"
)
assert_recursive_checkout(unit_coverage_checkout, "network-unit.yml iOS coverage checkout")
assert_required_run_gate(
  unit_coverage_run,
  "network-unit.yml",
  "Collect iOS network coverage",
  "Scripts/run-network-coverage.sh"
)
assert(unit_validation, "network-unit.yml must read the source-controlled Android ref pin")
assert(android_steps.count { |step| step["name"] == "Checkout Android repo" } == 1,
       "network-unit.yml must checkout the Android repo exactly once")
assert(unit_validation_index && unit_checkout_index && unit_validation_index < unit_checkout_index,
       "network-unit.yml must read the Android ref pin before checkout")
assert_android_ref_pin_step(unit_validation, "network-unit.yml", "android-unit")
assert(unit_checkout.dig("with", "ref") == "${{ steps.android_pin.outputs.android_ref }}",
       "network-unit.yml Android checkout must use the source-controlled Android ref pin")
assert(unit_checkout.dig("with", "repository") == ANDROID_CI_REPOSITORY,
       "network-unit.yml Android checkout must use the source-controlled Android repository")
assert(unit_checkout.dig("with", "submodules") == "recursive",
       "network-unit.yml Android checkout must fetch submodules recursively")
assert(!unit_checkout.key?("if"), "network-unit.yml Android checkout must not be conditionally skipped")
assert_required_run_gate(
  unit_run,
  "network-unit.yml",
  "Run Android JVM network tests",
  "Scripts/run-network-unit-tests.sh"
)
assert(unit_run.dig("env", "MAVIO_NETWORK_CONTRACT_FIXTURES") == "${{ github.workspace }}/mavio_ios/NetworkContractFixtures",
       "network-unit.yml must pass MAVIO_NETWORK_CONTRACT_FIXTURES explicitly")
assert(unit_wrapper_validation, "network-unit.yml must validate Android Gradle wrapper before running Gradle")
assert(unit_wrapper_validation_index && unit_run_index && unit_wrapper_validation_index < unit_run_index,
       "network-unit.yml must validate Android Gradle wrapper before Android Gradle tests")
assert_required_run_gate(
  unit_wrapper_validation,
  "network-unit.yml",
  "Validate Android Gradle wrapper",
  "Scripts/validate-gradle-wrapper.sh"
)
assert(unit_dependency_validation, "network-unit.yml must validate Android dependency verification before running Gradle")
assert(unit_dependency_validation_index && unit_run_index && unit_dependency_validation_index < unit_run_index,
       "network-unit.yml must validate Android dependency verification before Android Gradle tests")
assert(unit_wrapper_validation_index && unit_dependency_validation_index &&
       unit_wrapper_validation_index < unit_dependency_validation_index,
       "network-unit.yml must validate Android Gradle wrapper before dependency verification")
assert(unit_dependency_validation.dig("working-directory") == "mavio_android",
       "network-unit.yml Android dependency verification validator must run from mavio_android")
assert_required_run_gate(
  unit_dependency_validation,
  "network-unit.yml",
  "Validate Android dependency verification",
  "bash Scripts/validate-gradle-dependency-verification.sh"
)

real_steps = fetch_path(real_backend, "jobs", "real-backend", "steps")
real_ios_checkout = checkout_step(real_steps, "Checkout iOS repo")
real_validation = checkout_step(real_steps, "Read Android ref pin")
real_checkout = checkout_step(real_steps, "Checkout Android repo")
real_run = checkout_step(real_steps, "Run synchronized real backend tests")
real_wrapper_validation = checkout_step(real_steps, "Validate Android Gradle wrapper")
real_dependency_validation = checkout_step(real_steps, "Validate Android dependency verification")
real_network_ci_validation = checkout_step(real_steps, "Validate network CI configuration")
real_avd_provisioning = checkout_step(real_steps, "Provision Android AVD")
real_validation_index = step_index(real_steps, "Read Android ref pin")
real_checkout_index = step_index(real_steps, "Checkout Android repo")
real_wrapper_validation_index = step_index(real_steps, "Validate Android Gradle wrapper")
real_dependency_validation_index = step_index(real_steps, "Validate Android dependency verification")
real_network_ci_validation_index = step_index(real_steps, "Validate network CI configuration")
real_avd_provisioning_index = step_index(real_steps, "Provision Android AVD")
real_run_index = step_index(real_steps, "Run synchronized real backend tests")
real_triggers = real_backend["on"] || real_backend[true]
real_skip_device_tests = real_run.dig("env", "MAVIO_SKIP_DEVICE_TESTS")
real_inputs = real_triggers.fetch("workflow_dispatch").fetch("inputs", {})

assert_only_allowed_run_steps(
  real_steps,
  "network-real-backend.yml",
  "real-backend",
  [
    "Read Android ref pin",
    "Validate network CI configuration",
    "Provision Android AVD",
    "Validate Android Gradle wrapper",
    "Validate Android dependency verification",
    "Run synchronized real backend tests"
  ]
)
assert_only_allowed_uses_steps(
  real_steps,
  "network-real-backend.yml",
  "real-backend",
  {
    "Checkout iOS repo" => "actions/checkout",
    "Checkout Android repo" => "actions/checkout",
    "Set up JDK 17" => "actions/setup-java",
    "Upload logs" => "actions/upload-artifact"
  }
)
assert_recursive_checkout(real_ios_checkout, "network-real-backend.yml iOS checkout")
assert(!real_inputs.key?("run_device_tests"),
       "network-real-backend.yml release gate must not expose a run_device_tests input")
assert(!real_inputs.key?("base_url"),
       "network-real-backend.yml must not expose base_url as workflow_dispatch input")
assert(real_skip_device_tests.nil?,
       "network-real-backend.yml release gate must not set MAVIO_SKIP_DEVICE_TESTS")
assert(real_run.dig("env", "MAVIO_TEST_BASE_URL") == "${{ secrets.MAVIO_TEST_BASE_URL || vars.MAVIO_TEST_BASE_URL }}",
       "network-real-backend.yml must read the real-backend base URL from secret/variable instead of workflow input")
assert(real_validation, "network-real-backend.yml must read the source-controlled Android ref pin")
assert(real_steps.count { |step| step["name"] == "Checkout Android repo" } == 1,
       "network-real-backend.yml must checkout the Android repo exactly once")
assert(real_validation_index && real_checkout_index && real_validation_index < real_checkout_index,
       "network-real-backend.yml must read the Android ref pin before checkout")
assert_android_ref_pin_step(real_validation, "network-real-backend.yml", "real-backend")
assert(!real_checkout.key?("if"), "network-real-backend.yml Android checkout must not be conditionally skipped")
assert(real_checkout.dig("with", "ref") == "${{ steps.android_pin.outputs.android_ref }}",
       "network-real-backend.yml Android checkout must use the source-controlled Android ref pin")
assert(real_checkout.dig("with", "repository") == ANDROID_CI_REPOSITORY,
       "network-real-backend.yml Android checkout must use the source-controlled Android repository")
assert(real_checkout.dig("with", "submodules") == "recursive",
       "network-real-backend.yml Android checkout must fetch submodules recursively")
assert_required_run_gate(
  real_run,
  "network-real-backend.yml",
  "Run synchronized real backend tests",
  "Scripts/run-cross-platform-network-tests.sh"
)
assert(real_run.dig("env", "MAVIO_SKIP_ANDROID") == "0",
       "network-real-backend.yml must not skip Android when required Android CI config is missing")
assert(real_run.dig("env", "MAVIO_RELEASE_GATE") == "1",
       "network-real-backend.yml must run synchronized tests in release-gate mode")
assert(real_run.dig("env", "MAVIO_NETWORK_CONTRACT_FIXTURES") == "${{ github.workspace }}/mavio_ios/NetworkContractFixtures",
       "network-real-backend.yml must pass MAVIO_NETWORK_CONTRACT_FIXTURES explicitly")
assert(real_wrapper_validation, "network-real-backend.yml must validate Android Gradle wrapper before running Gradle")
assert(real_wrapper_validation_index && real_run_index && real_wrapper_validation_index < real_run_index,
       "network-real-backend.yml must validate Android Gradle wrapper before real backend tests")
assert_required_run_gate(
  real_wrapper_validation,
  "network-real-backend.yml",
  "Validate Android Gradle wrapper",
  "Scripts/validate-gradle-wrapper.sh"
)
assert(real_dependency_validation, "network-real-backend.yml must validate Android dependency verification before running Gradle")
assert(real_dependency_validation_index && real_run_index && real_dependency_validation_index < real_run_index,
       "network-real-backend.yml must validate Android dependency verification before real backend tests")
assert(real_wrapper_validation_index && real_dependency_validation_index &&
       real_wrapper_validation_index < real_dependency_validation_index,
       "network-real-backend.yml must validate Android Gradle wrapper before dependency verification")
assert(real_dependency_validation.dig("working-directory") == "mavio_android",
       "network-real-backend.yml Android dependency verification validator must run from mavio_android")
assert_required_run_gate(
  real_dependency_validation,
  "network-real-backend.yml",
  "Validate Android dependency verification",
  "bash Scripts/validate-gradle-dependency-verification.sh"
)
assert(real_network_ci_validation, "network-real-backend.yml must run the network CI configuration validator")
assert(real_network_ci_validation.dig("working-directory") == "mavio_ios",
       "network-real-backend.yml network CI validator must run from mavio_ios")
assert_required_run_gate(
  real_network_ci_validation,
  "network-real-backend.yml",
  "Validate network CI configuration",
  'env -i HOME="$HOME" PATH="/usr/bin:/bin:/usr/sbin:/sbin" /usr/bin/ruby --disable=gems Scripts/validate-network-ci-config.rb'
)
assert(real_network_ci_validation_index && real_run_index && real_network_ci_validation_index < real_run_index,
       "network-real-backend.yml network CI validator must run before synchronized tests")
assert(real_network_ci_validation_index && real_wrapper_validation_index &&
       real_network_ci_validation_index < real_wrapper_validation_index,
       "network-real-backend.yml network CI validator must run before Android wrapper validation")
assert(real_avd_provisioning, "network-real-backend.yml must provision the default Android AVD before synchronized tests")
assert(real_network_ci_validation_index && real_avd_provisioning_index &&
       real_network_ci_validation_index < real_avd_provisioning_index,
       "network-real-backend.yml network CI validator must run before Android AVD provisioning")
assert(real_avd_provisioning_index && real_run_index && real_avd_provisioning_index < real_run_index,
       "network-real-backend.yml Android AVD provisioning must run before synchronized tests")
real_avd_run = real_avd_provisioning.fetch("run")
assert(real_avd_run.include?("sdkmanager") &&
       real_avd_run.include?("system-images;android-${android_api_level};${android_image_channel};${android_abi}") &&
       real_avd_run.include?("arm64-v8a") &&
       real_avd_run.include?("x86_64"),
       "network-real-backend.yml Android AVD provisioning must install the expected Android system image for the runner architecture")
assert(real_avd_provisioning.dig("env", "MAVIO_ANDROID_AVD_NAME") == "MavioNetworkApiTest" &&
       real_avd_run.include?("avdmanager create avd") &&
       real_avd_run.include?('emulator -list-avds | grep -qx "$MAVIO_ANDROID_AVD_NAME"') &&
       real_avd_run.include?('--name "$MAVIO_ANDROID_AVD_NAME"'),
       "network-real-backend.yml Android AVD provisioning must create the default MavioNetworkApiTest AVD")

["Scripts/run-real-backend-tests.sh", "Scripts/run-cross-platform-network-tests.sh"].each do |path|
  body = script(path)
  assert(body.include?("redact_stream"),
         "#{path} must define a stream redaction helper for secret-bearing command output")
  assert(body.scan("redact_stream <").length >= 2,
         "#{path} must pipe captured timeout/stdout/stderr output through redact_stream")
  assert(!body.include?('VERIFICATION_CODE="$VERIFICATION_CODE" perl'),
         "#{path} must not pass the raw verification code to a child perl process through env")
  assert(!body.include?('printf "Verification code: %s\\n" "$VERIFICATION_CODE"'),
         "#{path} must not print the raw real-backend verification code")
  assert(!body.include?('printf "Base URL: %s\\n" "$BASE_URL"'),
         "#{path} must not print the raw real-backend base URL")
  assert(!body.include?('failed against %s\\n" "$BASE_URL"'),
         "#{path} must not print the raw real-backend base URL in failure attribution")
  assert(body.include?("MAVIO_ALLOW_DEFAULT_TEST_VERIFICATION_CODE"),
         "#{path} must require explicit opt-in for the local default verification code")
  assert_redaction_behavior(path)
  assert_timeout_command_redaction_behavior(path)
  assert_timeout_temp_files_cleaned_on_interrupt(path)
end

["Scripts/run-cross-platform-network-tests.sh", "Scripts/run-network-unit-tests.sh", "Scripts/run-network-coverage.sh"].each do |path|
  assert_all_gradle_invocations_are_hardened(path)
  assert_android_gradle_wrapper_rechecked_before_invocations(path)
  assert_no_android_gradle_trust_file_mutation(path)
end
assert_android_gradle_private_home_cleanup("Scripts/run-cross-platform-network-tests.sh", "run_android_gradle_with_timeout")
assert_android_gradle_private_home_cleanup("Scripts/run-network-unit-tests.sh", "run_android_gradle")
assert_android_gradle_private_home_cleanup("Scripts/run-network-coverage.sh", "run_android_gradle")

unit_runner = script("Scripts/run-network-unit-tests.sh")
assert(unit_runner.include?("phase_ios_backend_smoke_tool_tests"),
       "run-network-unit-tests.sh must define an iOS backend smoke tool test phase")
assert(unit_runner.include?('run_phase "iOS backend smoke tool tests" phase_ios_backend_smoke_tool_tests'),
       "run-network-unit-tests.sh must run iOS backend smoke tool tests in the iOS unit gate")
assert(unit_runner.include?('skip_phase "iOS backend smoke tool tests" "MAVIO_SKIP_IOS=1"'),
       "run-network-unit-tests.sh must explicitly skip backend smoke tool tests only when iOS is skipped")
assert(unit_runner.include?("-only-testing:MavioTests/RealBackendConfigurationTests"),
       "run-network-unit-tests.sh iOS app network wiring phase must include RealBackendConfigurationTests")
assert(unit_runner.include?("assert_ios_app_xctest_executed"),
       "run-network-unit-tests.sh must fail if its app XCTest targets are skipped or not executed")
assert_exact_jdk17_selection_behavior
assert(unit_runner.include?(":mavio-app-networking:check"),
       "run-network-unit-tests.sh Android phase must run mavio-app-networking check so Jacoco coverage verification is part of the unit gate")
assert(!unit_runner.include?(":mavio-app-networking:test"),
       "run-network-unit-tests.sh Android phase must not bypass mavio-app-networking check with test-only execution")

assert_cross_platform_runner_timeout_shape
[
  "Scripts/run-cross-platform-network-tests.sh",
  "Scripts/run-real-backend-tests.sh",
  "Scripts/run-network-unit-tests.sh",
  "Scripts/run-network-coverage.sh"
].each do |path|
  assert_no_fixed_timeout_kill_sleep(path)
end
assert_termination_grace_validated("Scripts/run-real-backend-tests.sh", "MAVIO_REAL_BACKEND_TERMINATION_GRACE_SECONDS")
assert_termination_grace_validated("Scripts/run-network-unit-tests.sh", "MAVIO_TEST_TERMINATION_GRACE_SECONDS")
assert_termination_grace_validated("Scripts/run-network-coverage.sh", "MAVIO_COVERAGE_TERMINATION_GRACE_SECONDS")

[
  "Scripts/run-cross-platform-network-tests.sh",
  "Scripts/run-network-unit-tests.sh",
  "Scripts/run-network-coverage.sh"
].each do |path|
  body = script(path)
  assert(body.include?('MAVIO_SKIP_IOS:-}" == "1" && "${MAVIO_SKIP_ANDROID:-}" == "1"') &&
         body.include?("refusing to pass with both MAVIO_SKIP_IOS=1 and MAVIO_SKIP_ANDROID=1"),
         "#{path} must fail instead of passing when every platform phase is skipped")
end
cross_platform_runner = script("Scripts/run-cross-platform-network-tests.sh")
assert(cross_platform_runner.include?('MAVIO_RELEASE_GATE:-}" == "1" && "${MAVIO_SKIP_DEVICE_TESTS:-}" == "1"') &&
       cross_platform_runner.include?("refusing to pass with MAVIO_RELEASE_GATE=1 and MAVIO_SKIP_DEVICE_TESTS=1"),
       "run-cross-platform-network-tests.sh must fail instead of passing when release-gate device phases are skipped")
assert_network_strict_evidence_behavior
assert_release_gate_runner_requires_explicit_base_url("Scripts/run-cross-platform-network-tests.sh")
assert_release_gate_runner_requires_explicit_base_url("Scripts/run-real-backend-tests.sh")
assert_release_gate_runner_rejects_default_verification_code("Scripts/run-cross-platform-network-tests.sh")
assert_release_gate_runner_rejects_default_verification_code("Scripts/run-real-backend-tests.sh")
assert_debug_info_plist_has_no_insecure_transport_exception
assert_app_network_environment_validator_mutations
assert_volosophy_openapi_documentation_validator_mutation
assert_real_backend_runner_defaults_to_https("Scripts/run-cross-platform-network-tests.sh")
assert_real_backend_runner_defaults_to_https("Scripts/run-real-backend-tests.sh")
assert_real_backend_runner_rejects_cleartext_without_opt_in("Scripts/run-cross-platform-network-tests.sh")
assert_real_backend_runner_rejects_cleartext_without_opt_in("Scripts/run-real-backend-tests.sh")
assert_ios_package_coverage_fails_closed
assert_ios_app_critical_coverage_guard_behavior
assert_gradle_invocation_segment_behavior
assert_android_gradle_runner_hardening_behavior
assert_android_coverage_runner_invokes_app_gate
assert_dirty_git_files_behavior
assert_ios_dirty_path_coverage
assert_forbidden_ios_coverage_env_behavior
assert_network_contract_fixture_env_override_behavior
assert_persistent_env_mutation_behavior
assert_conditional_required_job_behavior
assert_allowed_uses_step_behavior
assert_validator_android_repo_override_behavior
assert_android_ref_pin_step_gate_behavior
assert_real_backend_cleanup_is_bounded
assert_real_backend_parent_secret_cleanup
assert_real_backend_secret_file_handoff
assert_cross_platform_release_gate_platform_skips_fail_closed
assert_cross_platform_emulator_cleanup_is_bounded
assert_android_real_backend_infra
assert_real_backend_runner_has_execution_guards
assert_real_backend_docs_do_not_inline_verification_code
assert_backend_plan_credentials_are_runtime_only
assert_no_dirty_git_files(
  ROOT,
  "iOS root",
  IOS_NETWORK_DIRTY_PATHS
)
assert_no_dirty_git_files(
  ANDROID_REPO,
  "Android sibling checkout",
  ANDROID_NETWORK_DIRTY_PATHS
) if android_repo_available?
assert_no_dirty_git_files(
  File.join(ROOT, "Packages/MavioNetwork"),
  "iOS MavioNetwork package",
  [
    "Sources/MavioNetwork",
    "Tests/MavioNetworkTests"
  ]
)

puts "network CI configuration ok"
