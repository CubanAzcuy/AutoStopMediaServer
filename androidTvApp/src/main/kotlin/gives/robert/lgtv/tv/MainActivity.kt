package gives.robert.lgtv.tv

import android.os.Bundle
import androidx.activity.ComponentActivity
import androidx.activity.compose.setContent
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.remember
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.lifecycle.lifecycleScope
import androidx.tv.material3.MaterialTheme
import androidx.tv.material3.Surface
import androidx.tv.material3.SurfaceDefaults
import gives.robert.lgtv.feature.start.api.Start
import gives.robert.lgtv.presenter.LocalPresenterFactory
import gives.robert.lgtv.presenter.RetainedAcrossConfigurationChanges
import gives.robert.lgtv.tv.navigation.AppNavigation
import gives.robert.lgtv.ui.appTypography
import gives.robert.lgtv.ui.board.LocalBoardStyle
import gives.robert.lgtv.ui.board.boardStyleOf
import gives.robert.lgtv.ui.glass.Backdrop
import gives.robert.lgtv.ui.glass.GeometricImages
import gives.robert.lgtv.ui.glass.LocalBackdrop
import gives.robert.lgtv.ui.glass.LocalBackgroundSeed
import kotlin.random.Random
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch

class MainActivity : ComponentActivity() {

    private var seed = 0

    override fun onSaveInstanceState(outState: Bundle) {
        super.onSaveInstanceState(outState)
        outState.putInt(BACKDROP_SEED, seed)
    }

    private companion object {
        const val BACKDROP_SEED = "backdropSeed"
    }

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        val graph = (application as LookingGlassApplication).graph
        // One generated background per launch, shared by every screen (kept across rotation).
        val backdropSeed = savedInstanceState?.getInt(BACKDROP_SEED) ?: Random.nextInt()
        seed = backdropSeed
        // Drawing it takes ~250 ms on the SHIELD; start now, off the main thread, so the first screen finds it ready.
        lifecycleScope.launch(Dispatchers.Default) { GeometricImages.get(backdropSeed) }

        setContent {
            val backdrop = remember { Backdrop() }
            LaunchedEffect(backdrop) { backdrop.watchFocus(applicationContext) }   // the watcher: after composition, cancelled with it
            val loadingStyle by graph.displaySettings.loadingStyle.collectAsState(initial = null)

            MaterialTheme(typography = appTypography()) {
                // Surface sets the default content colour, so text is readable on the dark background.
                Surface(
                    modifier = Modifier.fillMaxSize(),
                    colors = SurfaceDefaults.colors(
                        containerColor = AppBackground,
                        contentColor = Color.White,
                    ),
                ) {
                    // Presenters come from the Metro graph; routes get them with rememberPresenter<T>().
                    CompositionLocalProvider(
                        LocalPresenterFactory provides graph.presenterFactory,
                        LocalBackgroundSeed provides backdropSeed,
                        LocalBackdrop provides backdrop,
                        LocalBoardStyle provides boardStyleOf(loadingStyle),
                    ) {
                        // A blank Hello world screen to build on. The server flow (ServerSelect /
                        // ServerAdd) is still registered in AppNavigation; switch back here when ready.
                        RetainedAcrossConfigurationChanges {
                            AppNavigation(startDestination = Start, signInManager = graph.signInManager)
                        }
                    }
                }
            }
        }
    }
}

/** The app's background colour, behind every screen (the window's). */
private val AppBackground = Color(0xFF1E1F23)
