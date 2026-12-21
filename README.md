# NppMac

Éditeur de texte et de code natif pour macOS, inspiré de **Notepad++** : onglets, coloration syntaxique, recherche/remplacement avec expressions régulières, encodages, macros, et un **éditeur hexadécimal natif (« Hexedit »)** intégré à chaque document.

Développé en Swift avec AppKit (TextKit 1), sans Electron, Qt ni dépendance externe.

![NppMac — éditeur](docs/screenshot-editor.png)

| Vue hexadécimale | Recherche / remplacement |
| --- | --- |
| ![Hex view](docs/screenshot-hex.png) | ![Find bar](docs/screenshot-find.png) |

## Prérequis et compilation

- macOS 14 ou ultérieur (développé et testé sur macOS 27.3 « Golden Gate », Xcode 27.3 / Swift 6.4).
- Aucune dépendance : `swift build` suffit.

```bash
cd ~/Projets/NppMac
./build.sh                 # build release + assemblage de build/NppMac.app
./build.sh debug           # variante debug (aussi : --debug, -d)
./build.sh release         # variante release explicite (aussi : --release, -r)
./build.sh --help          # affiche l'utilisation
open build/NppMac.app
```

`build.sh [debug|release]` (release par défaut) compile la configuration choisie, copie le binaire et `Resources/Info.plist` dans `build/NppMac.app`, puis signe l'application en ad-hoc (`codesign -s -`).

### Options en ligne de commande

```bash
build/NppMac.app/Contents/MacOS/NppMac fichier1.txt fichier2.swift
build/NppMac.app/Contents/MacOS/NppMac --hex donnees.bin      # ouvre en vue hexadécimale
build/NppMac.app/Contents/MacOS/NppMac --find fichier.swift     # ouvre avec la barre Rechercher
build/NppMac.app/Contents/MacOS/NppMac --shortcuts              # ouvre la fenêtre Raccourcis clavier
build/NppMac.app/Contents/MacOS/NppMac --selftest              # 511 vérifications sans interface
```

Options de capture (développement) : `--snapshot sortie.png`, `--light`, `--dark`, `--wrap`, `--invisibles`, `--shortcuts`.

## Fonctionnalités

### Fenêtre, onglets et session
- Fenêtre unique avec barre d'onglets personnalisée (style Notepad++) : onglet actif, indicateur de modification ●, fermeture, bouton « + », clic droit (fermer les autres onglets), glisser-déposer de fichiers.
- Barre d'état : position/longueur à gauche et au centre ; à droite, boutons radio **ASCII / Hex** pour basculer la vue du document courant (synchronisés avec ⇧⌘H et le menu View) et sélecteurs directs pour **l'encodage du document courant**, la **police** monospacée, la **taille** (7–72 pt, synchronisée avec le zoom) et la **fin de ligne par défaut** des nouveaux documents.
- Ouverture de plusieurs fichiers, fichiers récents, réouverture d'un fichier déjà ouvert (focus sur son onglet).
- Restauration de session : onglets ouverts, onglets actifs, position du curseur et du défilement, préférences d'encodage/fin de ligne/langue, **sauvegarde des documents non enregistrés** (y compris le contenu brut en mode hexadécimal) dans `~/Library/Application Support/NppMac/session/`.
- Fermeture avec demande d'enregistrement (onglet, fenêtre, application).

### Éditeur de texte
- Coloration syntaxique pour une soixantaine de langages : C/C++/Objective-C, Swift, Python, JavaScript/TypeScript, Java, C#, Kotlin, Go, Rust, Ruby, PHP, HTML/XML/CSS, JSON, YAML, TOML, Markdown, SQL, shell, PowerShell, Makefile, Dockerfile, LaTeX, assembleur, diff, etc.
- Numéros de ligne (gouttière cliquable pour sélectionner des lignes), surbrillance de la ligne courante, signets (F2).
- Indentation automatique, Tab/Shift-Tab (tabulations réelles ou espaces configurable), retour à la ligne (word wrap), zoom (⌘+/−/0), caractères invisibles (espaces, tabulations, fins de ligne ¶).
- Annuler/Rétablir par document (UndoManager dédié), y compris pour le mode hexadécimal.
- Auto-complétion des mots du document (Ctrl+Espace).
- Recherche de l'accolade correspondante.
- Copier le chemin complet / le nom du fichier, impression.

### Recherche et remplacement
- Barre Rechercher/Remplacer intégrée à la fenêtre : Rechercher suivant/précédent, Remplacer, Tout remplacer, options Casse, Mot entier, Regex, Dans la sélection, Boucle.
- Surlignage de tous les résultats, résultat courant distinct, compteur de correspondances ; modèles de remplacement regex (`$1`, `$2`…).
- **Rechercher dans les fichiers** : parcours récursif d'un dossier (ou dossier seul), options casse/mot entier/regex, ignore les dossiers techniques (`.git`, `node_modules`, `.build`, `DerivedData`, `Pods`, etc.), les fichiers cachés, binaires, vides ou > 8 Mo ; résultats en tableau (fichier, ligne, texte) ; double-clic pour ouvrir le fichier à la ligne et sélectionner la correspondance.

### Encodages et fins de ligne
- Encodages : UTF-8, UTF-8 avec BOM, UTF-16 LE/BE avec ou sans BOM, ISO-8859-1, ISO-8859-15, Windows-1252/1251/1250, Mac Roman, ASCII, Shift-JIS, EUC-JP, GB18030, Big5, EUC-KR.
- Détection automatique à l'ouverture (BOM puis heuristiques), conservation de l'encodage et du type de fin de ligne (LF, CRLF, CR) à l'enregistrement ; le texte est normalisé en LF en interne.
- Menus : conversion de l'encodage courant, **Recharger avec l'encodage**, conversion des fins de ligne.

### Édition de lignes et de texte
- Dupliquer / supprimer / déplacer (haut/bas) la ou les lignes sélectionnées.
- Tri de lignes (croissant/décroissant), jointure de lignes, suppression des espaces en fin de ligne.
- Commenter / décommenter avec le jeton du langage (`//`, `#`, `--`, `<!-- -->`, etc.), indenter/désindenter.
- **Formater le code source** (⌃⇧F, Édition > Formater le code source) : équivalent natif du plugin « Source Code Formatter » (AStyle) de Code::Blocks. Formate la sélection (lignes sélectionnées) ou tout le document : indentation d'après les préférences tabulations/espaces et largeur de tabulation, accolades à la ligne (style Allman/ANSI pour C, C++, Objective-C, Java, C#) ou attachées (Swift, JavaScript, TypeScript, Kotlin, Scala, Groovy, Dart, Go, Rust, Zig, Protobuf), espaces autour des opérateurs, directives de préprocesseur en colonne zéro, étiquettes `case`/`default` alignées ; chaînes, caractères, commentaires et expressions régulières JavaScript préservés ; annulation en une seule étape. Désactivé en mode hexadécimal et pour les langages sans accolades (texte brut, Python, etc.). Un bouton **Formater le code source** dans la barre d'état, en bas de la fenêtre, déclenche la même action que le menu (activé dans les mêmes conditions).
- Majuscules, minuscules, inversion de casse.

### Hexedit — éditeur hexadécimal natif (⇧⌘H, ou ⌥⌘H)
- Bascule texte ⇄ hexadécimal sans quitter l'onglet avec **⇧⌘H** (l'ancien raccourci ⌥⌘H reste actif) ; en mode hexadécimal, les octets bruts du fichier sur disque sont affichés (pas de ré-encodage).
- Affichage configurable : **8, 16 ou 32 octets par ligne** via le sélecteur « Bytes/row » de la barre d'outils, avec une **séparation visuelle tous les 8 octets** sur la ligne (colonnes hexadécimales et ASCII) ; le choix est mémorisé dans les préférences.
- Édition au nibble près (clavier hexadécimal), insertion/suppression d'octets (⌫, Suppr), sélection à la souris ou au clavier (Maj+flèches), Tout sélectionner.
- Copier / couper / coller en hexadécimal (le texte collé est interprété comme hexa, sinon en UTF-8).
- Rechercher dans les octets (mode Hexa ou Texte, précédent/suivant, avec bouclage), aller à l'offset (hexadécimal).
- Coloration : zéros, imprimables, non-imprimables, octets modifiés par rapport au fichier d'origine.
- Annuler/Rétablir natif (UndoManager du document), barre d'outils dédiée, en-tête des colonnes, statut (offset, sélection, taille).
- À l'enregistrement, les octets bruts sont écrits tels quels ; en quittant le mode hexadécimal, le texte est ré-décodé depuis les octets.

### Macros
- Enregistrement des frappes (regroupées en étapes insérer/remplacer), rejeu sur le document courant en **une seule étape d'annulation**.
- Sauvegarde des macros au format JSON dans `~/Library/Application Support/NppMac/macros/`, exécution depuis le menu Macro.

### Préférences
- Police (familles monospacées), taille, largeur de tabulation, tabulations/espaces, indentation auto, retour à la ligne, numéros de ligne, ligne courante, caractères invisibles, fins de ligne.
- Thème : Système / Clair / Sombre (couleurs dynamiques, application immédiate à toutes les fenêtres).
- **Langue de l'interface : English / Français** (Préférences > Apparence). La bascule est immédiate et sans redémarrage : menus, barre d'état, barre Rechercher/Remplacer, barre d'outils hexadécimale, fenêtres Préférences, Rechercher dans les fichiers et Raccourcis clavier, noms des documents non enregistrés, messages et alertes suivants sont mis à jour ; les fenêtres déjà ouvertes conservent leur état. Le choix est mémorisé et l'anglais reste la langue par défaut. « Rétablir les valeurs par défaut » réinitialise aussi la langue à l'anglais.
- Encodage et fin de ligne par défaut des nouveaux documents, restauration de session.

### Aide
- **Help > Keyboard Shortcuts** (⌥⌘/) : fenêtre native avec tableau groupé par catégories (File, Edit, Search, View, Macro, Window, Application), colonnes **Shortcut** et **Action**, lignes d'en-tête non sélectionnables, fenêtre redimensionnable et fermeture par Échap ou ⌘W.

## Raccourcis clavier

| Action | Raccourci |
| --- | --- |
| Nouveau / Ouvrir / Enregistrer / Enregistrer sous | ⌘N / ⌘O / ⌘S / ⇧⌘S |
| Tout enregistrer / Recharger depuis le disque / Imprimer | ⌥⌘S / ⌘R / ⌘P |
| Fermer l'onglet / Fermer tous les onglets | ⌘W / ⇧⌘W |
| Annuler / Rétablir | ⌘Z / ⇧⌘Z |
| Dupliquer la ligne / Supprimer la ligne | ⌘D / ⇧⌘K |
| Déplacer la ligne (haut/bas) | ⌥⌘↑ / ⌥⌘↓ |
| Indenter / Désindenter / Commenter | ⌘] / ⌘[ / ⌘/ |
| Formater le code source (sélection ou document) | ⌃⇧F |
| Joindre les lignes / Fin de ligne suivante | ⌘J |
| Rechercher / Suivant / Précédent / Remplacer | ⌘F / ⌘G / ⇧⌘G / ⌥⌘F |
| Rechercher dans les fichiers | ⇧⌘F |
| Aller à la ligne / Accolade correspondante | ⌘L / ⌘B |
| Signet (basculer / suivant / précédent) | ⌘F2 / F2 / ⇧F2 |
| Zoom avant / arrière / réinitialiser | ⌘= / ⌘− / ⌘0 |
| Retour à la ligne | ⌥⌘W |
| Vue hexadécimale | ⇧⌘H (ou ⌥⌘H) |
| Plein écran | ⌃⌘F |
| Macro : enregistrer / jouer | ⇧⌘R / ⇧⌘P |
| Onglet suivant / précédent | ⌃Tab / ⇧⌃Tab |
| Complétion de mot | ⌃Espace |

## Structure du projet

```
Sources/NppMac/
├── App/            main.swift, AppDelegate.swift, SelfTest.swift
├── Editor/         EditorViewController, CodeTextView, CodeLayoutManager (invisibles),
│                   EditorOperations, SourceFormatter, FindReplaceBar,
│                   LineNumberRulerView,
│                   TabBarView, StatusBarView
├── Hex/            HexEditorView.swift (vue hexadécimale + barre d'outils)
├── Syntax/         Language.swift (~60 langages), SyntaxHighlighter.swift
├── Support/        Document.swift, EncodingSupport.swift, LineEnding.swift,
│                   Theme.swift, Preferences.swift, MacroManager.swift,
│                   SessionStore.swift, Localization.swift, Utils.swift
└── Windows/        MainWindowController + MainWindowMore (actions & validation),
                    MenuManager.swift, FindInFilesWindowController.swift,
                    PreferencesWindowController.swift, ShortcutsWindowController.swift
Resources/Info.plist
Resources/AppIcon.icns        icône de l'application
Resources/AppIcon-render.swift  source vectorielle de l'icône (rendu 1024×1024)
build.sh
docs/              captures d'écran
```

Principes clés :
- Pile TextKit 1 montée manuellement (NSTextStorage → CodeLayoutManager → NSTextContainer) pour disposer de `NSRulerView` (numéros de ligne), des attributs temporaires de recherche et d'un dessin personnalisé des caractères invisibles.
- Un `UndoManager` par `Document`, partagé entre la vue texte et la vue hexadécimale.
- Le texte interne est en LF ; la conversion vers le type de fin de ligne du document se fait à l'enregistrement.
- Les couleurs passent par `NSColor(name:dynamicProvider:)` pour suivre automatiquement le thème clair/sombre.

## Tests

```bash
swift build
.build/debug/NppMac --selftest
```

Le test intégré (511 vérifications) couvre : encodages/BOM/détection binaire, fins de ligne, moteur de recherche (littéral, casse, mot entier, regex, portée), chargement/enregistrement de documents, mode hexadécimal au niveau document, mise en page hexadécimale (8/16/32 octets par ligne, groupes de 8, hit-testing, barre d'outils et préférence), coloration syntaxique, **formateur de code source** (accolades Allman/attachées, indentation, opérateurs, chaînes/commentaires/préprocesseur, formatage de la sélection, validation du menu, bouton de la barre d'état, annulation, localisation), opérations d'édition et Undo/Redo, macros, intégration de la fenêtre principale (onglets, raccourcis ⇧⌘H/⌥⌘H, recherche, remplacement, signets, zoom, session), barre d'état (boutons radio ASCII/Hex synchronisés avec le menu et le raccourci, encodage du document, police, taille synchronisée avec le zoom, fin de ligne par défaut, nouvel onglet), tableau des raccourcis clavier (catégories, colonnes, cellules et hauteurs de lignes), préférences, recherche dans les fichiers, et **interface bilingue anglais/français** (sélecteur de langue, traduction non vide de tous les libellés, bascule immédiate des menus et de toutes les fenêtres ouvertes, statuts de recherche, noms des documents non enregistrés, retour à l'anglais et persistance du choix).

## Parité avec Notepad++ : ce qui reste à faire

NppMac vise la parité fonctionnelle avec Notepad++, mais celle-ci s'atteint par itérations. État honnête :

**Déjà là** : onglets, coloration syntaxique, recherche/remplacement regex, rechercher dans les fichiers, encodages, conversion EOL, macros, signets, session, préférences, impression, opérations sur les lignes, tri, commentaires, formatage du code source (⌃⇧F), auto-indentation, auto-complétion de mots, vue hexadécimale native (8/16/32 octets par ligne, groupes de 8), thèmes clair/sombre, interface bilingue anglais/français, icône d'application personnalisée, restaurer la dernière session.

**Pas encore implémenté (feuille de route)** :
- Système de plugins (API compatible Npp ou équivalent natif).
- Éditeur de colonnes / multi-curseurs / sélection rectangulaire.
- Vue scindée (split view) et vue synchronisée.
- Liste des fonctions (Function List), minimap, pliage de code (folding).
- Auto-complétion contextuelle par langage (API, snippets, appel de fonction), en plus de la complétion de mots.
- Recherche/remplacement multi-lignes et expressions régulières avec décorations avancées, historique de recherche persistant.
- Comparaison de documents, tri naturel/par colonne, conversion en tableaux.
- Modes d'indentation avancés par langage, détection automatique de l'encodage plus fine (ICU/uchardet), jeux de caractères exotiques supplémentaires.
- Rechercher dans les fichiers : filtres d'extension, inclusion/exclusion de dossiers, remplacement dans les fichiers, annulation.
- Macros : édition, raccourcis clavier assignables, macros enregistrées avec les actions de recherche.
- Onglets : réorganisation par glisser-déposer, épinglage, groupes, coloration par type de fichier.
- Accessibilité, autres langues d'interface au-delà de l'anglais et du français, notarisation.
