package gives.robert.lgtv.sdk.api.library

data class Library(val id: String, val name: String, val type: LibraryType)

/** The kinds of library shown. Music and other libraries are left out. */
enum class LibraryType { MOVIES, SHOWS }
