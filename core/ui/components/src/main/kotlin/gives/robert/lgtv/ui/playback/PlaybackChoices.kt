package gives.robert.lgtv.ui.playback

import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.focusable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.itemsIndexed
import androidx.compose.foundation.lazy.rememberLazyListState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.focus.FocusRequester
import androidx.compose.ui.focus.focusRequester
import androidx.compose.ui.focus.onFocusChanged
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.tooling.preview.Preview
import androidx.compose.ui.unit.dp
import androidx.tv.material3.Icon
import androidx.tv.material3.MaterialTheme
import androidx.tv.material3.Text
import gives.robert.lgtv.ui.R
import gives.robert.lgtv.ui.TvPreviewSurface
import gives.robert.lgtv.ui.glass.GlassSheet
import gives.robert.lgtv.ui.glass.LocalGlassColors
import gives.robert.lgtv.ui.requestWhenReady
import gives.robert.lgtv.ui.showItem

/** The things a viewer can pick before playing. The screen localizes the names. */
enum class PlaybackSetting { Version, Audio, Subtitles }

/**
 * What will play: for each setting, its options and which one is picked. Insertion-ordered
 * (Version, Audio, Subtitles); a setting with nothing to pick from (no audio tracks) is left out.
 * The presenter makes it ([playbackChoicesOf]); [PlaybackSummary] and [PlaybackOptionsSheet] draw it.
 */
typealias PlaybackChoices = Map<PlaybackSetting, PlaybackChoice>

/**
 * One setting's options. [selectedId]: the picked option's id (null = the option whose id is null,
 * e.g. subtitles "Off").
 */
data class PlaybackChoice(
    val options: List<PlaybackOption>,
    val selectedId: String?,
) {
    val selected: PlaybackOption? get() = options.firstOrNull { it.id == selectedId }

    /** Worth opening a list for: there's something else to pick. */
    val changeable: Boolean get() = options.size > 1
}

/**
 * One option, as text the presenter made: [label] "English", [detail] "Dolby TrueHD · 7.1 · Atmos",
 * and [short], the one-chip form for [PlaybackChips]: "English (Dolby TrueHD 7.1 Atmos)".
 * [id]: what the presenter gets back when it's picked (a version or track id; null for "Off").
 */
data class PlaybackOption(val id: String?, val label: String, val detail: String? = null, val short: String = label)

/**
 * What will play as a row of small dark chips, like a player's info strip:
 * `4K HDR10 (HEVC)` `🔈 English (DTS 5.1)` `▭ Off`. OK on a chip calls [onOpen] with its setting
 * (open [PlaybackOptionsSheet] for it). A chip with nothing else to pick (one audio track, one
 * version) shows a lock and isn't focusable.
 */
@Composable
fun PlaybackChips(
    choices: PlaybackChoices,
    onOpen: (PlaybackSetting) -> Unit,
    modifier: Modifier = Modifier,
) {
    Row(modifier, horizontalArrangement = Arrangement.spacedBy(10.dp), verticalAlignment = Alignment.CenterVertically) {
        choices.forEach { (setting, choice) ->
            val text = choice.selected?.short ?: return@forEach
            var focused by remember { mutableStateOf(false) }
            val shape = RoundedCornerShape(8.dp)
            val ink = if (focused) Color.Black else Color.White
            Row(
                Modifier
                    .onFocusChanged { focused = it.isFocused }
                    .then(if (choice.changeable) Modifier.clickable { onOpen(setting) } else Modifier.focusable(false))
                    .background(if (focused) Color.White else Color.Black.copy(alpha = 0.55f), shape)
                    .padding(horizontal = 10.dp, vertical = 5.dp),
                horizontalArrangement = Arrangement.spacedBy(6.dp),
                verticalAlignment = Alignment.CenterVertically,
            ) {
                val icon = when (setting) {
                    PlaybackSetting.Version -> R.drawable.ic_video
                    PlaybackSetting.Audio -> R.drawable.ic_audio
                    PlaybackSetting.Subtitles -> R.drawable.ic_subtitles
                }
                if (icon != null) {
                    Icon(painterResource(icon), contentDescription = setting.title(), tint = ink, modifier = Modifier.size(16.dp))
                }
                Text(text, style = MaterialTheme.typography.labelLarge, color = ink, maxLines = 1)
                if (!choice.changeable) LockIcon(ink)
            }
        }
    }
}

/**
 * What will play, one line per setting: its name, the pick and its details, and a › when there's
 * something else to pick. OK on a line calls [onOpen] with its setting: open [PlaybackOptionsSheet]
 * for it.
 *
 * ```
 * var picking by remember { mutableStateOf<PlaybackSetting?>(null) }
 * PlaybackSummary(state.playback, onOpen = { picking = it })
 * picking?.let { PlaybackOptionsSheet(it, state.playback, onSelect = { id -> … }, onDismiss = { picking = null }) }
 * ```
 */
@Composable
fun PlaybackSummary(
    choices: PlaybackChoices,
    onOpen: (PlaybackSetting) -> Unit,
    modifier: Modifier = Modifier,
) {
    Column(modifier, verticalArrangement = Arrangement.spacedBy(4.dp)) {
        choices.forEach { (setting, choice) ->
            val picked = choice.selected
            ChoiceLine(
                name = setting.title(),
                value = picked?.short ?: "—",
                detail = picked?.detail,
                onClick = if (choice.changeable) ({ onOpen(setting) }) else null,
            )
        }
    }
}

/**
 * The options for [setting] in a [GlassSheet], the picked one ticked and focused first. OK picks
 * one ([onSelect], by id) and closes; BACK closes. Show it while something is being picked:
 * `picking?.let { PlaybackOptionsSheet(it, state.playback, onSelect = { id -> … }, onDismiss = { picking = null }) }`.
 */
@Composable
fun PlaybackOptionsSheet(
    setting: PlaybackSetting,
    choices: PlaybackChoices,
    onSelect: (String?) -> Unit,
    onDismiss: () -> Unit,
) {
    val choice = choices[setting] ?: return
    GlassSheet(onDismiss) {
        Text(setting.title(), style = MaterialTheme.typography.headlineSmall, color = LocalGlassColors.current.onGlass)
        Spacer(Modifier.height(16.dp))
        OptionList(
            choice,
            onPicked = { id ->
                onSelect(id)
                onDismiss()
            },
        )
    }
}

/** [choice]'s options, the picked one focused when it appears. */
@Composable
private fun OptionList(choice: PlaybackChoice, onPicked: (String?) -> Unit) {
    val pickedFocus = remember { FocusRequester() }
    val listState = rememberLazyListState()
    val pickedIndex = choice.options.indexOfFirst { option -> option.id == choice.selectedId }.coerceAtLeast(0)
    LazyColumn(state = listState, verticalArrangement = Arrangement.spacedBy(4.dp)) {
        itemsIndexed(choice.options, key = { _, option -> option.id ?: "\u0000off" }, contentType = { _, _ -> "option" }) { index, option ->
            val picked = option.id == choice.selectedId
            ChoiceLine(
                name = null,
                // The chip's wording ("4K Dolby Vision P7 (HEVC)"), so the options match what's shown.
                value = option.short,
                detail = option.detail,
                picked = picked,
                onClick = { onPicked(option.id) },
                modifier = if (index == pickedIndex) Modifier.focusRequester(pickedFocus) else Modifier,
            )
        }
    }
    // The picked one may be further down than the list shows: scroll to it, then focus it.
    LaunchedEffect(choice.selectedId) {
        listState.showItem(pickedIndex)
        pickedFocus.requestWhenReady()
    }
}

/**
 * One line: an optional [name] column ("AUDIO"), the [value] and its [detail] under it, and a
 * check when [picked] or a › when [onClick] opens more. Not focusable without [onClick].
 * Focused, it turns solid white with black text (like the chips), so the selection is plain.
 * Fonts by the typography table: the value in the buttons font, the rest in the metadata font.
 */
@Composable
fun ChoiceLine(
    name: String?,
    value: String,
    detail: String?,
    onClick: (() -> Unit)?,
    modifier: Modifier = Modifier,
    picked: Boolean = false,
) {
    var focused by remember { mutableStateOf(false) }
    val ink = if (focused) Color.Black else LocalGlassColors.current.onGlass
    val shape = RoundedCornerShape(12.dp)
    Row(
        modifier
            .fillMaxWidth()
            .onFocusChanged { focused = it.isFocused }
            .then(if (onClick != null) Modifier.clickable(onClick = onClick) else Modifier.focusable(false))
            .background(if (focused) Color.White else Color.Transparent, shape)
            .padding(horizontal = 14.dp, vertical = 10.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        if (name != null) {
            Text(
                name.uppercase(),
                style = MaterialTheme.typography.labelSmall,
                color = ink.copy(alpha = 0.7f),
                modifier = Modifier.width(110.dp),
            )
        }
        Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(2.dp)) {
            Text(value, style = MaterialTheme.typography.labelLarge, color = ink, maxLines = 1, overflow = TextOverflow.Ellipsis)
            if (!detail.isNullOrEmpty()) {
                Text(detail, style = MaterialTheme.typography.bodySmall, color = ink.copy(alpha = 0.75f), maxLines = 1, overflow = TextOverflow.Ellipsis)
            }
        }
        when {
            picked -> Text("✓", style = MaterialTheme.typography.labelLarge, color = ink)
            name != null && onClick != null -> Text("›", style = MaterialTheme.typography.labelLarge, color = ink.copy(alpha = if (focused) 1f else 0.6f))
            name != null -> LockIcon(ink)
        }
    }
}

/** Nothing else to pick: the only version or track there is. */
@Composable
private fun LockIcon(ink: Color) {
    Icon(painterResource(R.drawable.ic_lock), contentDescription = "Only one", tint = ink.copy(alpha = 0.7f), modifier = Modifier.size(14.dp))
}

/** The setting's name, as shown. */
private fun PlaybackSetting.title(): String = when (this) {
    PlaybackSetting.Version -> "Version"
    PlaybackSetting.Audio -> "Audio"
    PlaybackSetting.Subtitles -> "Subtitles"
}

@Preview(name = "Playback summary", widthDp = 640, heightDp = 260)
@Composable
internal fun PlaybackSummaryPreview() {
    TvPreviewSurface {
        PlaybackSummary(SamplePlaybackChoices, onOpen = {}, modifier = Modifier.padding(24.dp).width(520.dp))
    }
}

/** Example choices, for previews and the gallery. */
val SamplePlaybackChoices: PlaybackChoices = mapOf(
    PlaybackSetting.Version to PlaybackChoice(
        options = listOf(
            PlaybackOption("uhd", "4K Dolby Vision P7", "MKV · 62 Mbps", short = "4K Dolby Vision P7 (HEVC)"),
            PlaybackOption("hd", "1080p", "MKV · 18 Mbps", short = "1080p (H.264)"),
        ),
        selectedId = "uhd",
    ),
    PlaybackSetting.Audio to PlaybackChoice(
        options = listOf(
            PlaybackOption("1", "English", "Default", short = "English (TrueHD 7.1 Atmos)"),
            PlaybackOption("2", "English", "Commentary", short = "English (DD 5.1)"),
            PlaybackOption("3", "French", null, short = "French (DD+ 5.1)"),
        ),
        selectedId = "1",
    ),
    PlaybackSetting.Subtitles to PlaybackChoice(
        options = listOf(
            PlaybackOption(null, "Off"),
            PlaybackOption("10", "English", "SDH", short = "English (SRT)"),
            PlaybackOption("11", "English", null, short = "English Forced (PGS)"),
            PlaybackOption("12", "Spanish", null, short = "Spanish (SRT)"),
        ),
        selectedId = null,
    ),
)
