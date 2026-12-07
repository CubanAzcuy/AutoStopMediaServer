package gives.robert.lgtv.feature.accounts.impl.accounts

import androidx.compose.runtime.Composable
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import gives.robert.lgtv.navigation.Navigator
import gives.robert.lgtv.presenter.rememberPresenter
import gives.robert.lgtv.presenter.rememberPresenterHost

@Composable
fun AccountsRoute(navigator: Navigator) {
    val presenter = rememberPresenter<AccountsPresenter>()
    val host = rememberPresenterHost(presenter, initial = AccountsState(), navigator = navigator)
    val state by host.state.collectAsState()
    AccountsScreen(state = state)
}
