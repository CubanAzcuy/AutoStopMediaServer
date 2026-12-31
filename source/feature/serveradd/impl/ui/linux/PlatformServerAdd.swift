import CoreUI
import SwiftMultiplatform
import SwiftMultiplatformRuntime

@Composable
func platformCodeCopier() -> (any CodeCopier)? { nil }

/// Never here: the title stands above the panel.
let platformPanelSitsBeside: ((_ width: CGFloat, _ height: CGFloat) -> Bool)? = nil
