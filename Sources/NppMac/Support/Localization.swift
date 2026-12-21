import Foundation

/// Interface languages available in Preferences.
enum AppLanguage: String, CaseIterable {
    case english = "en"
    case french = "fr"

    /// Endonym shown in the language selector (same spelling in every language).
    var title: String {
        switch self {
        case .english: return "English"
        case .french: return "Français"
        }
    }
}

extension Prefs {
    /// Persisted interface language code (`en` or `fr`). Defaults to English.
    static var language: String {
        get {
            let raw = UserDefaults.standard.string(forKey: "language") ?? AppLanguage.english.rawValue
            return AppLanguage(rawValue: raw)?.rawValue ?? AppLanguage.english.rawValue
        }
        set {
            UserDefaults.standard.set(newValue, forKey: "language")
            NotificationCenter.default.post(name: didChangeNotification, object: nil)
        }
    }

    static var appLanguage: AppLanguage {
        AppLanguage(rawValue: language) ?? .english
    }
}

/// Lightweight in-app localization. English source strings double as dictionary keys,
/// so the English interface stays byte-for-byte identical to the original text while
/// French comes from `french`. Strings are resolved lazily, which lets every window
/// switch language immediately without losing state.
enum L10n {
    static var language: AppLanguage { Prefs.appLanguage }
    static var isFrench: Bool { language == .french }

    /// Translates an English source string for the current interface language.
    static func t(_ english: String) -> String {
        guard isFrench else { return english }
        return french[english] ?? english
    }

    /// Translates a format string, then formats it with the given arguments.
    static func f(_ english: String, _ args: CVarArg...) -> String {
        String(format: t(english), arguments: args)
    }

    /// Localizes an undo/redo action name recorded by AppKit or by NppMac.
    /// Unknown names (for example user-defined ones) are returned unchanged.
    static func undoAction(_ name: String) -> String {
        guard isFrench else { return name }
        if let translated = frenchUndoActions[name] { return translated }
        return french[name] ?? name
    }

    private static let frenchUndoActions: [String: String] = [
        "Typing": "la saisie",
        "Insert Text": "l’insertion de texte",
        "Paste": "le collage",
        "Cut": "la coupe",
        "Delete": "la suppression",
        "Edit Bytes": "la modification des octets",
        "Insert Byte": "l’insertion d’un octet",
        "Edit Byte": "la modification de l’octet",
        "Delete Bytes": "la suppression des octets",
        "Delete Byte": "la suppression de l’octet",
        "Cut Bytes": "la coupe des octets",
        "Paste Bytes": "le collage des octets",
        "Play Macro": "l’exécution de la macro"
    ]

    static let french: [String: String] = [
        // Application menu
        "About NppMac": "À propos de NppMac",
        "Preferences…": "Préférences…",
        "Services": "Services",
        "Hide NppMac": "Masquer NppMac",
        "Hide Others": "Masquer les autres",
        "Show All": "Tout afficher",
        "Quit NppMac": "Quitter NppMac",

        // Main menus
        "File": "Fichier",
        "Edit": "Édition",
        "Search": "Recherche",
        "View": "Affichage",
        "Encoding": "Encodage",
        "Language": "Langage",
        "Macro": "Macro",
        "Window": "Fenêtre",
        "Help": "Aide",
        "Application": "Application",

        // File menu
        "New": "Nouveau",
        "Open…": "Ouvrir…",
        "Open Recent": "Ouvrir récemment",
        "No Recent Files": "Aucun fichier récent",
        "Clear Menu": "Effacer le menu",
        "Close Tab": "Fermer l’onglet",
        "Close Other Tabs": "Fermer les autres onglets",
        "Close All Tabs": "Fermer tous les onglets",
        "Save": "Enregistrer",
        "Save As…": "Enregistrer sous…",
        "Save a Copy…": "Enregistrer une copie…",
        "Save All": "Tout enregistrer",
        "Reload from Disk": "Recharger depuis le disque",
        "Print…": "Imprimer…",

        // Edit menu
        "Undo": "Annuler",
        "Redo": "Rétablir",
        "Undo %@": "Annuler %@",
        "Redo %@": "Rétablir %@",
        "Cut": "Couper",
        "Copy": "Copier",
        "Paste": "Coller",
        "Delete": "Supprimer",
        "Select All": "Tout sélectionner",
        "Duplicate Line": "Dupliquer la ligne",
        "Delete Line": "Supprimer la ligne",
        "Move Line Up": "Déplacer la ligne vers le haut",
        "Move Line Down": "Déplacer la ligne vers le bas",
        "Indent": "Indenter",
        "Outdent": "Désindenter",
        "Toggle Comment": "Commenter / décommenter",
        "Format Source Code": "Formater le code source",
        "Format the selection or the whole document (⌃⇧F)": "Formater la sélection ou tout le document (⌃⇧F)",
        "Uppercase": "Majuscules",
        "Lowercase": "Minuscules",
        "Invert Case": "Inverser la casse",
        "Sort Lines Ascending": "Trier les lignes par ordre croissant",
        "Sort Lines Descending": "Trier les lignes par ordre décroissant",
        "Trim Trailing Whitespace": "Supprimer les espaces en fin de ligne",
        "Join Lines": "Joindre les lignes",
        "Word Completion": "Complétion de mot",
        "Copy Full Path": "Copier le chemin complet",
        "Copy File Name": "Copier le nom du fichier",

        // Search menu
        "Find…": "Rechercher…",
        "Find Next": "Rechercher le suivant",
        "Find Previous": "Rechercher le précédent",
        "Replace…": "Remplacer…",
        "Find in Files…": "Rechercher dans les fichiers…",
        "Go to Line…": "Aller à la ligne…",
        "Go to Matching Brace": "Aller à l’accolade correspondante",
        "Bookmarks": "Signets",
        "Toggle Bookmark": "Ajouter / supprimer un signet",
        "Next Bookmark": "Signet suivant",
        "Previous Bookmark": "Signet précédent",
        "Clear All Bookmarks": "Effacer tous les signets",

        // View menu
        "Zoom In": "Zoom avant",
        "Zoom Out": "Zoom arrière",
        "Reset Zoom": "Réinitialiser le zoom",
        "Word Wrap": "Retour à la ligne",
        "Word wrap": "Retour à la ligne",
        "Normal Text File": "Fichier texte normal",
        "Show Line Numbers": "Afficher les numéros de ligne",
        "Show Whitespace and Tab": "Afficher les espaces et tabulations",
        "Show End of Line": "Afficher les fins de ligne",
        "Highlight Current Line": "Surligner la ligne courante",
        "Hex View": "Vue hexadécimale",
        "Toggle Hex View": "Afficher / masquer la vue hexadécimale",
        "Theme": "Thème",
        "Enter Full Screen": "Passer en plein écran",
        "Always on Top": "Toujours au premier plan",
        "Follow System": "Suivre le système",
        "Light": "Clair",
        "Dark": "Sombre",

        // Encoding menu
        "Reload with Encoding": "Recharger avec l’encodage",
        "Line Endings": "Fins de ligne",

        // Macro menu
        "Start Recording": "Démarrer l’enregistrement",
        "Stop Recording": "Arrêter l’enregistrement",
        "Start / Stop Recording": "Démarrer / arrêter l’enregistrement",
        "Play Current Macro": "Exécuter la macro courante",
        "Save Current Macro…": "Enregistrer la macro courante…",
        "No Saved Macros": "Aucune macro enregistrée",
        "Current macro: %d step": "Macro courante : %d étape",
        "Current macro: %d steps": "Macro courante : %d étapes",
        "Play Macro": "Exécuter la macro",
        "Save Macro": "Enregistrer la macro",
        "Enter a name for this macro:": "Saisissez un nom pour cette macro :",
        "Could not save the macro.": "Impossible d’enregistrer la macro.",
        "Could not load the macro.": "Impossible de charger la macro.",

        // Window menu
        "Next Tab": "Onglet suivant",
        "Previous Tab": "Onglet précédent",
        "Minimize": "Réduire",
        "Zoom": "Zoom",
        "Bring All to Front": "Tout ramener au premier plan",

        // Help
        "Keyboard Shortcuts": "Raccourcis clavier",
        "Open this list anytime with ⌥⌘/.": "Ouvrez cette liste à tout moment avec ⌥⌘/.",
        "Shortcut": "Raccourci",
        "Action": "Action",
        "Close": "Fermer",
        "A native macOS code editor inspired by Notepad++.\nBuilt with AppKit and Swift, with a built-in hex editor.": "Un éditeur de code natif pour macOS inspiré de Notepad++.\nDéveloppé avec AppKit et Swift, avec un éditeur hexadécimal intégré.",

        // Dialogs & common buttons
        "OK": "OK",
        "Cancel": "Annuler",
        "Reload": "Recharger",
        "Go": "Aller",
        "Choose": "Choisir",
        "Open": "Ouvrir",
        "Browse…": "Parcourir…",
        "Done": "Terminé",
        "Don’t Save": "Ne pas enregistrer",
        "Choose one or more files to open": "Choisissez un ou plusieurs fichiers à ouvrir",
        "Save a copy of the document": "Enregistrer une copie du document",
        "Could not save a copy.": "Impossible d’enregistrer une copie.",
        "Could not open “%@”.": "Impossible d’ouvrir « %@ ».",
        "Could not save “%@”.": "Impossible d’enregistrer « %@ ».",
        "Could not reload “%@”.": "Impossible de recharger « %@ ».",
        "Could not reload with %@.": "Impossible de recharger avec %@.",
        "Reload “%@”?": "Recharger « %@ » ?",
        "Your unsaved changes will be lost.": "Vos modifications non enregistrées seront perdues.",
        "The document will be reloaded from disk and unsaved changes will be lost.": "Le document sera rechargé depuis le disque et les modifications non enregistrées seront perdues.",
        "Do you want to save the changes made to “%@”?": "Voulez-vous enregistrer les modifications apportées à « %@ » ?",
        "Your changes will be lost if you don’t save them.": "Vos modifications seront perdues si vous ne les enregistrez pas.",
        "Save changes to “%@” before quitting?": "Enregistrer les modifications apportées à « %@ » avant de quitter ?",
        "Go to Line": "Aller à la ligne",
        "Line number (1 – %d):": "Numéro de ligne (1 – %d) :",

        // Preferences window
        "Preferences": "Préférences",
        "Editor": "Éditeur",
        "Appearance": "Apparence",
        "New Documents & Session": "Nouveaux documents et session",
        "Font:": "Police :",
        "Font size:": "Taille de police :",
        "Tab width:": "Largeur de tabulation :",
        "Language:": "Langue :",
        "Theme:": "Thème :",
        "Default encoding:": "Encodage par défaut :",
        "Default line ending:": "Fin de ligne par défaut :",
        "Insert spaces instead of tabs": "Insérer des espaces au lieu des tabulations",
        "Auto-indent on new line": "Indentation automatique sur une nouvelle ligne",
        "Show line numbers": "Afficher les numéros de ligne",
        "Highlight current line": "Surligner la ligne courante",
        "Show space and tab characters": "Afficher les espaces et tabulations",
        "Show end-of-line characters": "Afficher les fins de ligne",
        "Remember open tabs and unsaved documents": "Mémoriser les onglets ouverts et les documents non enregistrés",
        "Restore Defaults": "Rétablir les valeurs par défaut",
        "%d column": "%d colonne",
        "%d columns": "%d colonnes",
        "System Monospaced": "Système monospace",
        "new %d": "nouveau %d",
        "new": "nouveau",

        // Status bar
        "System Mono": "Mono système",
        "ASCII": "ASCII",
        "Hex": "Hex",
        "Text": "Texte",
        "Show the document as text (ASCII view)": "Afficher le document en texte (vue ASCII)",
        "Show the document as hexadecimal bytes (Hex view)": "Afficher le document en octets hexadécimaux (vue Hex)",
        "ASCII view": "Vue ASCII",
        "Hex view": "Vue Hex",
        "Status bar settings": "Réglages de la barre d’état",
        "Document encoding": "Encodage du document",
        "Encoding of the current document": "Encodage du document courant",
        "Encoding of the current document: %@": "Encodage du document courant : %@",
        "Encoding of the current document (no document open)": "Encodage du document courant (aucun document ouvert)",
        "Editor font family": "Police de l’éditeur",
        "Editor font family: %@": "Police de l’éditeur : %@",
        "Editor font size": "Taille de police de l’éditeur",
        "Editor font size: %d pt": "Taille de police de l’éditeur : %d pt",
        "Default line ending": "Fin de ligne par défaut",
        "Default line ending for new documents": "Fin de ligne par défaut des nouveaux documents",
        "Default line ending for new documents: %@": "Fin de ligne par défaut des nouveaux documents : %@",
        "Default EOL: %@": "Fin de ligne : %@",

        // Status bar readouts
        "Offset: 0x%08X (%d)": "Décalage : 0x%08X (%d)",
        "Sel: 0x%08X–0x%08X (%d bytes)": "Sél. : 0x%08X–0x%08X (%d octets)",
        "HEX  %@": "HEX  %@",
        "Size: %d bytes   Rows: %d": "Taille : %d octets   Lignes : %d",
        "Ln %d, Col %d   Sel %d   Pos %d": "Lig. %d, Col %d   Sél. %d   Pos %d",
        "Length: %d   Lines: %d": "Longueur : %d   Lignes : %d",

        // Find / replace bar
        "Find:": "Rechercher :",
        "Find in document": "Rechercher dans le document",
        "Replace:": "Remplacer :",
        "Replacement text": "Texte de remplacement",
        "Replace": "Remplacer",
        "Replace All": "Tout remplacer",
        "Match case": "Respecter la casse",
        "Whole word": "Mot entier",
        "Regex": "Expression régulière",
        "In selection": "Dans la sélection",
        "Wrap around": "Boucler",
        "No matches": "Aucune correspondance",
        "No more matches": "Aucune autre correspondance",
        "%d match": "%d correspondance",
        "%d matches": "%d correspondances",
        "%d file": "%d fichier",
        "%d files": "%d fichiers",
        "%d of %d": "%d sur %d",
        "Replaced 1 — %d remaining": "Remplacé 1 — %d restante(s)",
        "Replaced 1 — no more matches": "Remplacé 1 — aucune autre correspondance",
        "Invalid regular expression": "Expression régulière non valide",
        "Replaced %d occurrence": "Remplacé %d occurrence",
        "Replaced %d occurrences": "Remplacé %d occurrences",

        // Find in files window
        "Find in Files": "Rechercher dans les fichiers",
        "Text or regular expression": "Texte ou expression régulière",
        "Directory:": "Dossier :",
        "Folder to search": "Dossier à analyser",
        "In all subfolders": "Dans tous les sous-dossiers",
        "Find All": "Tout rechercher",
        "Line": "Ligne",
        "Line Text": "Texte de la ligne",
        "Directory not found.": "Dossier introuvable.",
        "Invalid regular expression.": "Expression régulière non valide.",
        "Searching…": "Recherche en cours…",
        "No matches found. Scanned %d files.": "Aucune correspondance. %d fichier(s) analysé(s).",
        " (limit reached)": " (limite atteinte)",
        "%@ in %@ — scanned %d files in %@s%@": "%@ dans %@ — %d fichier(s) analysé(s) en %@ s%@",

        // Hex view
        "Offset(h)": "Décal.(h)",
        "Offset (hex):": "Décalage (hex) :",
        "Find bytes or text…": "Rechercher des octets ou du texte…",
        "Previous": "Précédent",
        "Next": "Suivant",
        "Bytes/row:": "Octets/ligne :",
        "Bytes per row: groups of 8 bytes are separated": "Octets par ligne : les groupes de 8 octets sont séparés",
        "Bytes per row": "Octets par ligne",
        "Exit Hex View": "Quitter la vue hexadécimale",
        "Edit Bytes": "Modifier les octets",
        "Insert Byte": "Insérer un octet",
        "Edit Byte": "Modifier l’octet",
        "Delete Bytes": "Supprimer les octets",
        "Delete Byte": "Supprimer l’octet",
        "Cut Bytes": "Couper les octets",
        "Paste Bytes": "Coller les octets",

        // Document errors
        "The document has no file location.": "Le document n’a pas d’emplacement de fichier.",
        "The text cannot be encoded as %@.": "Le texte ne peut pas être encodé en %@."
    ]
}

/// Collects closures that assign localized strings to controls. `add` applies the
/// closure immediately and remembers it so `refresh()` can re-apply it whenever the
/// interface language changes. Closures should capture controls weakly.
final class LocalizationBag {
    private var appliers: [() -> Void] = []

    func add(_ apply: @escaping () -> Void) {
        appliers.append(apply)
        apply()
    }

    func refresh() {
        for apply in appliers { apply() }
    }
}
