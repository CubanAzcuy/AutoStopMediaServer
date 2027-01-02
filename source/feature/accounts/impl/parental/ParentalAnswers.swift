import CoreStorageApi
import DataAccountApi
import IntegrationsTraktApi
import SdkApi
import SdkSession
import SwiftMultiplatformRuntime

private let changeFailed = "That didn't work. Try again."

/// What a typed PIN or a picked option does: asks the repository, and writes what the screen shows
/// next into the presenter's progress.
struct ParentalAnswers {
    let subAccountRepository: any SubAccountRepository
    let traktAccounts: any TraktAccounts

    func readSaved() async throws -> ParentalSaved {
        ParentalSaved(
            hasPin: try await subAccountRepository.hasPin(),
            subAccounts: try await subAccountRepository.subAccounts(),
        )
    }

    /// A typed PIN or a picked option for the step `asked`, from asking the repository to what the
    /// screen shows next.
    @MainActor
    func answer(
        _ event: ParentalEvent,
        asked: Step,
        baseUrl: String,
        progress: MutableState<ParentalProgress>,
        traktLinks: [String: TraktLink],
    ) async {
        do {
            let result: ParentalAnswerResult
            switch event {
                case .pinEntered(let pin): result = try await answerPin(asked, pin: pin)
                case .optionPicked(let index):
                    result = try await answerOption(asked, index: index, traktLinks: traktLinks)
                default: result = .ignored
            }
            try await apply(
                result,
                asked: asked,
                baseUrl: baseUrl,
                progress: progress,
                traktLinks: traktLinks,
            )
        } catch {
            progress.value = progress.value.copy {
                $0.step = nil
                $0.wrong = false
                $0.notice = changeFailed
            }
        }
        progress.value = progress.value.copy { $0.isAnswering = false }
    }

    /// Takes what came of answering `asked` into `progress`. A step that was cancelled meanwhile
    /// asks for nothing more.
    @MainActor
    private func apply(
        _ result: ParentalAnswerResult,
        asked: Step,
        baseUrl: String,
        progress: MutableState<ParentalProgress>,
        traktLinks: [String: TraktLink],
    ) async throws {
        switch result {
            case .askNext(let step, let wrong, let lockedFor):
                guard progress.value.step == asked else { return }
                progress.value = progress.value.copy {
                    $0.step = step
                    $0.wrong = wrong
                    $0.lockedFor = lockedFor
                }
            case .done(let notice):
                let read = try await readSaved()
                progress.value = progress.value.copy {
                    $0.saved = .loaded(read)
                    if $0.step == asked { $0.step = nil }
                    $0.wrong = false
                    $0.notice = notice
                }
            case .pinSetThenAsk(let step):
                let read = try await readSaved()
                progress.value = progress.value.copy {
                    $0.saved = .loaded(read)
                    if $0.step == asked { $0.step = step }
                    $0.wrong = false
                    $0.lockedFor = nil
                }
            // Links the sub account (its code panel shows), or unlinks it.
            case .changeTrakt(let subAccountId):
                try await changeTrakt(
                    subAccountId,
                    account: traktKey(of: subAccountId, baseUrl: baseUrl),
                    link: traktLinks[subAccountId] ?? .notLinked,
                    progress: progress,
                )
            case .cancelled:
                progress.value = progress.value.copy {
                    $0.step = nil
                    $0.wrong = false
                }
            case .ignored:
                break
        }
    }

    @MainActor
    private func changeTrakt(
        _ subAccountId: String,
        account: AccountKey,
        link: TraktLink,
        progress: MutableState<ParentalProgress>,
    ) async throws {
        progress.value = progress.value.copy {
            $0.step = nil
            $0.wrong = false
        }
        switch link {
            case .notLinked, .failed, .starting, .waiting:
                traktAccounts.startLinking(account: account)
                progress.value = progress.value.copy {
                    $0.notice = nil
                    $0.traktLinking = subAccountId
                }
            case .linked:
                try await traktAccounts.unlink(account: account)
                progress.value = progress.value.copy { $0.notice = "Trakt unlinked" }
            case .unavailable:
                progress.value = progress.value.copy {
                    $0.notice = TraktText.rowDetail(.unavailable)
                }
        }
    }

    /// Saves once the last step is answered.
    private func answerPin(_ step: Step, pin: String) async throws -> ParentalAnswerResult {
        switch step {
            case .currentPin:
                if try await subAccountRepository.checkPin(pin) { return .askNext(.newPin()) }
                return .askNext(
                    .currentPin,
                    wrong: true,
                    lockedFor: subAccountRepository.pinLockedFor(),
                )
            case .newPin(let reason):
                return .askNext(.confirmPin(first: pin, reason: reason))
            case .confirmPin(let first, let reason):
                if pin != first { return .askNext(.newPin(reason: reason), wrong: true) }
                try await subAccountRepository.setPin(pin)
                return reason == .addingSubAccount
                    ? .pinSetThenAsk(.subName(name: "")) : .done(notice: "PIN set")
            case .subPin(let name):
                return .askNext(.subConfirmPin(name: name, first: pin))
            case .subConfirmPin(let name, let first):
                return pin != first
                    ? .askNext(.subPin(name: name), wrong: true)
                    : .askNext(.subLook(name: name, pin: pin))
            default:
                return .ignored
        }
    }

    /// Saves once the last step is answered. An index that isn't one of the step's options is
    /// ignored.
    private func answerOption(_ step: Step, index: Int, traktLinks: [String: TraktLink])
        async throws -> ParentalAnswerResult
    {
        switch step {
            case .subLook, .subTimed, .subAge:
                return try await answerNewSubAccount(step, index: index)
            case .change(let subAccountId):
                return .ofChange(
                    subAccountId: subAccountId,
                    index: index,
                    traktLink: traktLinks[subAccountId] ?? .notLinked,
                )
            case .changeLook, .changeTimed, .changeAge, .confirmRemove:
                return try await answerChange(step, index: index)
            default:
                return .ignored
        }
    }

    private func answerNewSubAccount(_ step: Step, index: Int) async throws -> ParentalAnswerResult
    {
        switch step {
            case .subLook(let name, let pin):
                guard let look = lookOf(index) else { return .ignored }
                return .askNext(.subTimed(name: name, pin: pin, look: look))
            case .subTimed(let name, let pin, let picked):
                return .askNext(.subAge(name: name, pin: pin, look: picked, timed: index == 1))
            case .subAge(let name, let pin, let picked, let timed):
                guard ParentalText.ages.indices.contains(index) else { return .ignored }
                _ = try await subAccountRepository.addSubAccount(
                    name: name,
                    pin: pin,
                    maxAge: ParentalText.ages[index],
                    look: picked,
                    timed: timed,
                )
                return .done(notice: "\(name)'s account added: pick it on the Accounts screen")
            default:
                return .ignored
        }
    }

    private func answerChange(_ step: Step, index: Int) async throws -> ParentalAnswerResult {
        switch step {
            case .changeLook(let subAccountId):
                guard let look = lookOf(index) else { return .ignored }
                try await subAccountRepository.setLook(id: subAccountId, look: look)
                return .done(notice: "Look changed")
            case .changeTimed(let subAccountId):
                try await subAccountRepository.setTimed(id: subAccountId, timed: index == 1)
                return .done(
                    notice: index == 1
                        ? "Time limit on: a time is asked at sign-in" : "Time limit off"
                )
            case .changeAge(let subAccountId):
                guard ParentalText.ages.indices.contains(index) else { return .ignored }
                try await subAccountRepository.setMaxAge(
                    id: subAccountId,
                    maxAge: ParentalText.ages[index],
                )
                return .done(notice: "Age limit changed")
            case .confirmRemove(let subAccountId):
                switch index {
                    case 0: return .cancelled
                    case 1:
                        try await subAccountRepository.remove(id: subAccountId)
                        return .done(notice: "Account removed")
                    default: return .ignored
                }
            default:
                return .ignored
        }
    }

    private func lookOf(_ index: Int) -> SubAccountLook? {
        SubAccountLook.allCases.indices.contains(index) ? SubAccountLook.allCases[index] : nil
    }

    /// A sub account's key, for its Trakt link.
    func traktKey(of subAccountId: String, baseUrl: String) -> AccountKey {
        AccountKey(baseUrl: baseUrl, accountId: SubAccountSession.accountIdOf(subAccountId))
    }
}
