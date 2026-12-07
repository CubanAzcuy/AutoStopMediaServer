package gives.robert.lgtv.presenter

import androidx.compose.runtime.Composable
import androidx.compose.runtime.remember
import androidx.compose.runtime.staticCompositionLocalOf
import dev.zacsweers.metro.Inject
import dev.zacsweers.metro.Provider
import kotlin.reflect.KClass

/**
 * Makes presenters from the Metro graph. Every presenter contributed with
 * `@ContributesIntoMap(AppScope::class) @ClassKey(X::class)` lands in [presenters];
 * each [create] call returns a new instance with its dependencies filled in.
 */
@Inject
class PresenterFactory(
    private val presenters: Map<KClass<*>, Provider<Presenter<*, *>>>,
) {
    fun <P : Presenter<*, *>> create(type: KClass<P>): P {
        val provider = presenters[type]
            ?: error("No presenter bound for ${type.simpleName}. Add @ContributesIntoMap(AppScope::class) @ClassKey(${type.simpleName}::class) @Inject to it.")
        @Suppress("UNCHECKED_CAST")
        return provider() as P
    }
}

/** The app's presenter factory, provided once at the root of the UI (MainActivity). */
val LocalPresenterFactory = staticCompositionLocalOf<PresenterFactory> {
    error("No PresenterFactory provided. Wrap the UI in CompositionLocalProvider(LocalPresenterFactory provides graph.presenterFactory).")
}

/** The presenter of type [P] for this screen, created once and kept while the screen is shown. */
@Composable
inline fun <reified P : Presenter<*, *>> rememberPresenter(): P {
    val factory = LocalPresenterFactory.current
    return remember(factory) { factory.create(P::class) }
}
