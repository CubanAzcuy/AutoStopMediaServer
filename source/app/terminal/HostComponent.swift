import CoreHostApi
import CoreHostImpl
import SafeDI

/// What the terminal app asks of the computer it runs on, each behind its protocol; `CoreHostImpl` has them for this system. The screens and
/// the start get these, never the system's own types. A test hands in its own.
@Instantiable(isRoot: true)
public final class HostComponent: Instantiable {
    @Instantiated(fulfilledByType: "SystemDataFolders") public let dataFolders: any DataFolders
    @Instantiated(fulfilledByType: "SystemLinkOpener") public let links: any LinkOpener
    @Instantiated(fulfilledByType: "SystemHostDevice") public let device: any HostDevice
    @Instantiated(fulfilledByType: "SystemProgramFinder") public let programs: any ProgramFinder

    public init(dataFolders: any DataFolders, links: any LinkOpener, device: any HostDevice, programs: any ProgramFinder) {
        self.dataFolders = dataFolders
        self.links = links
        self.device = device
        self.programs = programs
    }
}
