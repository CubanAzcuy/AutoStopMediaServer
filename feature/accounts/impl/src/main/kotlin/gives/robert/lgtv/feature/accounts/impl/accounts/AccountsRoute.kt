package gives.robert.lgtv.feature.accounts.impl.accounts

import androidx.compose.runtime.Composable
import gives.robert.lgtv.navigation.Navigator
import gives.robert.lgtv.presenter.rememberPresenter
import gives.robert.lgtv.presenter.rememberScreen

@Composable
fun AccountsRoute(navigator: Navigator) {
    val presenter = rememberPresenter<AccountsPresenter>()
    val screen = rememberScreen(presenter, navigator = navigator)
    AccountsScreen(screen = screen)
}
