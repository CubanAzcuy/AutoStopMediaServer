import CoreHostImpl

// What the servers are told this is, from the computer's own module (`CoreHostImpl`): the
// signatures of the other platforms' files.

func platformName() -> String { SystemHostDevice().systemName }

func platformDeviceName() -> String { SystemHostDevice().deviceName }
