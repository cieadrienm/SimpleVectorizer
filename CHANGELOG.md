# Changelog

La version de SimpleVectorizer vit à un seul endroit : `VERSION` dans `Scripts/bundle.sh` (G110).
Correctif : `x.y.Z` ; fonction : `x.Y.0` ; rupture : `X.0.0`.

## 0.7.9 — 2026-12-11

- **Fiabilité algorithmes & traceur AxiDraw** :
  - **Transformée en distance euclidienne exacte (`NeuralRidgeFilter.computeExactEDT`)** : calculs internes en double précision `Double` (supprime la perte ULP `Float32` sur grands scans), garde sur images vides et calcul fini de distance aux bords pour les masques 100 % encrés.
  - **Ajustement de Bézier (Philip Schneider) & optimiseur 2-opt (`BezierAndPlotterOptimizer`)** : dédoublonnage des sommets consécutifs identiques avant calcul des tangentes, couverture 2-opt complète incluant la dernière paire et le retournement unitaire de chemin, et garantie stricte de ne jamais retourner un parcours plus long que l'ordre d'entrée.
  - **Sécurité AxiDraw USB & annulation (`AxiDrawHardware`, `AxiDrawPlotterController`)** : boucle complète `Darwin.write` (gère écritures partielles / `EINTR`), relevage automatique du stylo (`SP,1`) en cas d'erreur USB en cours de tracé ou à la fermeture de l'app (`applicationWillTerminate` / `deinit`), bornage de `penDelayMs` et suppression de la course d'annulation après `Task.sleep` lors de `stopPlot()`.
  - **Cache de rendu & longévité 24h (`VectorRenderCache`, `VectorizerController`, `AppModel`)** : garde anti-`NaN`/`Inf` dans `VectorRenderCache.build`, relèvement du plafond d'épaisseur par bande à `64 px` en mode *Par trait*, plafonnement symétrique à 40 entrées des piles `undoStack` et `redoStack`, nettoyage `deinit` des sockets HTTP/OSC et gestion concurrente des connexions HTTP locales.
- **Polissage UI/UX, accessibilité & fluidité 120 Hz (`G46`, `G53`, `G54`)** :
  - Passage de tous les `Canvas` en rendu asynchrone (`rendersAsynchronously: true`) et isolation des sous-vues feuilles à haute fréquence (`ZoomOverlayBarView`, `AxiDrawLiveBannerView`, `StatusBarProgressText`).
  - Étiquettes d'accessibilité bilingues `.accessibilityLabel` et info-bulles `.help` complètes sur tous les boutons icônes, outils de canevas, modes de vue, calques stylos et contrôles de barre d'état.
  - Chiffres tabulaires `.monospacedDigit()` généralisés, retour visuel ambre accentué des messages flash dans la barre d'état et formatage propre de la date de build dans *À propos*.

## 0.7.8 — 2026-10-25

- Correction de l'élargissement et du rognage horizontal de la colonne latérale en mode **Traceur AxiDraw** (`ParameterSidebarView`, `Components`, `TopBarAndStatusBar`) :
  - Verrouillage strict de la largeur interne du contenu du `ScrollView` (`ParameterSidebarView.innerWidth = 296 pt`, `sidebarWidth = 324 pt`) pour empêcher `NSScrollView` de redimensionner et centrer son document au-delà de la colonne lorsque la vectorisation asynchrone se termine.
  - Répartition de la barre d'outils manuelle AxiDraw (`axiDrawJogToolbar`) sur 2 lignes de boutons flexibles (`TextButton(flexibleWidth: true)`) et contraintes de largeur sur les `Picker`, `FieldRow`, `SliderRow` et `StatusBar`.
- Correctifs moteur vectoriel, édition interactive, HTTP/MCP & conformité SimpleFamily :
  - **Rubans à épaisseur variable fermés** (`BezierAndPlotterOptimizer`, `SVGExporter`, `VectorRenderCache`) : génération de deux sous-chemins fermés à enroulement opposé (règle `nonzero`) sans couture d'embout arrondi sur les boucles fermées.
  - **Édition interactive en mode Illustration** (`VectorizerController`) : translation synchronisée de `outlineBeziers` lors du déplacement de traits, préservation du profil local `pointRadiiPx` lors de la simplification, scission et liaison de traits, et suppression des entrées d'historique Annuler sans effet.
  - **Canny, hachures, AxiDraw & SVG** : correction de la direction NMS diagonale (45° / 135°) dans `NeuralRidgeFilter.extractCannySkeleton`, préservation du premier point des segments de hachures dans `generateHatchPaths`, fermeture effective des contours fermés dans `AxiDrawCompiledJob`, et échappement XML des noms de calques dans `SVGExporter`.
  - **API HTTP / MCP & cycle de vie** : copie de `renderCache` dans `GET /v1/snapshot.png` (corrigeait les aperçus vectoriels vides via HTTP/MCP), boucle d'envoi complète `Darwin.send` pour les PNG/SVG volumineux, prise en charge des paramètres `outputMode`/`illustrationStrokeStyle`/`strokeWidthScale` sur `/v1/params`, et nettoyage `deinit` du moniteur clavier + garde fenêtre modale/Réglages dans `AppModel`.
  - **Polissage UI/UX & bilingue** : alignement sur une ligne des algorithmes dans la barre latérale, suppression du vouvoiement et des fuites FR en anglais, info-bulles avec raccourcis `(⌘1)`–`(⌘3)` / `(H/V/E/P)` dans `TopBar`, élargissement des feuilles `Raccourcis`, `OSC` et `Réglages` pour éliminer toute troncature, et correction de la géométrie d'overlay d'édition en vue Vecteur seul.
  - **Durcissement scène & compact (Pass 2)** : préservation du presse-papiers natif (`CommandGroup(after: .pasteboard)`, suppression du raccourci `.delete` nu dans le menu), garde `NaN`/`Inf` dans `OSCCodec.Value` et `AxiDrawCompiledJob`, détection de déconnexion/timeout USB dans `EBBSerialTransport`, boucle `Content-Length` + timeouts sur HTTP `/v1`, comparaison SemVer pré-version + script de mise à jour atomique avec rollback `$BACKUP` dans `SimpleUpdater`, encodage URL dans `SimpleVectorizerMCPCore`, et `TopBar` adaptative sans débordement dès `1024×680` (avec `100%` EN).

## 0.7.7 — 2026-10-25

- **Pilotage direct du traceur AxiDraw en USB (protocole série EiBotBoard / EBB)** (`AxiDrawHardware`, `AxiDrawPlotterController`) sans aucune dépendance externe :
  - Détection automatique des ports USB série macOS (`/dev/cu.usbmodem*`, `/dev/cu.usbserial*`) via `termios` POSIX et interrogation firmware `V`, avec bascule automatique sur un **Simulateur AxiDraw (Virtuel)** intégré lorsqu'aucun traceur physique n'est branché.
  - Prise en charge des modèles **AxiDraw V3 / SE (A4)**, **AxiDraw V3/A3 / SE/A3 (A3)** et **AxiDraw MiniKit 2 (A6)** en pas de `1/16` (`EM,1,1` — `80 pas/mm`) avec commandes de cinématique croisée CoreXY `XM`, configuration des butées servo `SC,4` / `SC,5`, levée/pose `SP,1` / `SP,0` et arrêt d'urgence `ES`.
  - **Commandes manuelles de mise en route** : test `Haut` (`SP,1`), test `Bas` (`SP,0`), `Origine (0, 0)`, `Libérer` les moteurs (`EM,0,0` pour positionner la tête à la main au coin de la feuille) et `Cadrer` (parcours du rectangle englobant stylo levé pour vérifier l'alignement papier).
  - **Tracé en direct & changement de stylo** : compilation sub-millimétrique des courbes de Bézier (`AxiDrawCompiledJob`), accumulation entière de pas sans dérive, pause automatique en `(0, 0)` entre les calques multi-stylos avec bannière d'invitation à changer de feutre, réticule de tête AxiDraw en temps réel sur le canevas et pilotage OSC (`/simplevectorizer/axidraw/*`) / HTTP (`/v1/axidraw`).

## 0.7.6 — 2026-10-25

- Deux modes de vectorisation distincts en tête de la barre latérale (**Mode de vectorisation** + badge rapide dans la barre d'outils) :
  - **Illustration SVG** (`VectorOutputMode.illustration`) : mesure le profil continu de demi-épaisseur locale le long de chaque trait via la transformée en distance euclidienne 2D exacte (`pointRadiiPx`) et propose deux rendus :
    - **Pleins & déliés (Ruban variable)** (`IllustrationStrokeStyle.variableRibbon`) : construit une enveloppe fermée en courbes de Bézier cubiques d'épaisseur variable (`outlineBeziers`, avec subdivision de De Casteljau et embouts arrondis) fidèle aux variations de pression du dessin original.
    - **Ligne centrale (Épaisseur par trait)** (`IllustrationStrokeStyle.perStrokeWidth`) : conserve une courbe centrale unique par trait mais attribue à chaque chemin son épaisseur propre mesurée (`strokeRadiusPx`).
    - Curseur **Facteur d'épaisseur** (`×0,30 … ×2,50`) réévalué en `< 15 ms` via le cache `Stage B`.
  - **Traceur AxiDraw** (`VectorOutputMode.axidraw`) : épaisseur mécanique uniforme par calque de stylo (`0,3 mm`, `0,5 mm`, etc.), classification multi-stylos par k-moyennes, mise en page papier et optimisation 2-opt, avec déploiement automatique de la section **Traceur AxiDraw & Multi-stylos**.

## 0.7.5 — 2026-10-25

- Accélération 120 Hz du rendu vectoriel sur les scènes complexes (`VectorRenderCache`) : pré-construction hors boucle des `Path` en espace pixel, grille spatiale `8×8` avec frustum culling (`visibleImageRect`), projection par une unique `CGAffineTransform` par calque (`Path.applying`) et rejet O(1) par boîte englobante lors du clic et de la sélection rectangle.
- Synchronisation stricte du zoom en vue **Côte à côte** (`BitmapCanvasRenderView`) : rendu du bitmap via le même `CanvasTransformGeometry` que la vue vectorielle, supprimant le blocage lié à la limite de texture CoreAnimation (`16384 px`) à fort grossissement.
- Mode d'aperçu **Noir sur blanc** (`B` / `⌘B`, bouton barre d'outils et inspecteur) : feuille blanche papier et traits à l'encre noire.
- Section **Traceur AxiDraw & Multi-stylos** repliable dans la barre latérale (repliée par défaut) pour alléger l'interface lors d'un usage SVG généraliste.

## 0.7.4 — 2026-10-25

- Rendu 100 % vectoriel indépendant de la résolution dans la vue vecteur (`VectorCanvasRenderView`) : suppression du `.scaleEffect` bitmap externe au profit d'une projection directe des courbes de Bézier cubiques dans l'espace écran Retina à chaque niveau de zoom (`Animatable`), et extension du zoom maximal jusqu'à **6400 %** (`64×`) sans aucune pixellisation.

## 0.7.3 — 2026-10-25

- Raccourci `Z` global à la fenêtre pour réinitialiser la vue (zoom 100 % et recentrage) avec une animation ressort fluide et rapide (`0,18 s`), actif quelle que soit la zone ayant le focus.

## 0.7.2 — 2026-10-25

- Correction du recalcul des traits lors du chargement d'une nouvelle image : suivi par compteur de révision d'image monotone (`imageRevision`), invalidation stricte du cache `Stage A` entre images et protection des `Binding` SwiftUI contre les réévaluations parasites lors des transitions de vue.
- Décodage d'image élargi via ImageIO (`CGImageSourceCreateThumbnailAtIndex` avec orientation EXIF et `startAccessingSecurityScopedResource`) et prise en charge complète du glisser-déposer (`URL`, `NSURL`, `Data`, `NSImage`).
- Indicateur de progression centré dans le panneau vectoriel pendant le calcul initial d'une nouvelle image.

## 0.7.1 — 2026-10-25

- Navigation Trackpad + Souris (`CanvasInteractiveNSView`) : pincement incrémental centré sous le curseur (sans repartir de zéro), défilement fluide à 2 doigts au trackpad, zoom molette souris centré sous le curseur, déplacement clic milieu/droit et confinement strict du hit-testing dans chaque panneau.
- Lancement à vide par défaut (sans image préchargée) avec écran d'accueil et menu `Fichier > Ouvrir récent`.
- Correction du pipeline **Contours Vision (ANE + Hachures)** (`visionContours`) : prétraitement RGBA 32 bits contrasté pour `VNDetectContoursRequest`, parcours de `topLevelContours` et filtrage par longueur géométrique en pixels.
- Outils d'édition directe des traits sur le canevas (`Déplacer H`, `Sélection V`, `Gomme E`, `Tracer P`) avec déplacement de traits et de sommets, changement de stylo (`1..4`), simplification, inversion de sens, liaison (`⌘J`), scission, suppression (`⌫`) et historique Annuler / Rétablir (`⌘Z` / `⇧⌘Z`).

## 0.7.0 — 2026-10-25

- Première version native macOS (SwiftPM, `macOS 15`, universelle sans dépendance externe) remplaçant l'ancien prototype Python/Flask (archivé dans `legacy/`).
- Quatre pipelines de vectorisation dédiés au dessin au trait et au traceur AxiDraw :
  - **Ligne centrale (Neural + Steger)** (`neuralCenterline`) : flou gaussien séparable `vDSP`, seuillage adaptatif par image intégrale, filtre de crête curviligne par valeurs propres de la Hessienne 2×2, amincissement morphologique 8-connexe de Guo-Hall par LUT, raffinement sous-pixel de Carsten Steger, traversée colinéaire des jonctions X/T et ajustement de courbes de Bézier cubiques de Philip Schneider.
  - **Contours Vision (ANE + Hachures)** (`visionContours`) : détection de contours fermés sur Apple Neural Engine (`VNDetectContoursRequest`) et remplissage optionnel des aplats sombres par hachures parallèles ou croisées.
  - **Squelette morphologique (Guo-Hall)** (`skeletonize`) : amincissement médian pur 8-connexe pour encrages nets et schémas techniques.
  - **Contours Canny (Double seuil)** (`cannyEdges`) : gradient de Sobel, suppression des non-maxima et suivi par hystérésis.
- Séparation automatique en **1 à 4 stylos** par épaisseur de trait : transformée en distance euclidienne 2D exacte (Meijster/Felzenszwalb) + mesure au 75ᵉ centile + classification par k-moyennes 1D en calques Inkscape numérotés (`1 - Stylo 1 (0.3mm)` … `4 - Stylo 4 (1.2mm)`).
- Optimisation du parcours de plume AxiDraw : plus proche voisin réversible + amélioration locale **2-opt** par calque, affichage des déplacements plume levée en pointillés et calcul du temps de tracé estimé.
- Mise en page physique en millimètres (**A4, A3, A5, A6** portrait/paysage ou dimensions pixels d'origine), marges, échelle et décalages X/Y.
- Ligne de commande sans tête (`--vectorize`, `--preset`, `--snapshot`, `--self-test`), serveur OSC UDP (`:9140` / `:9141`), API HTTP locale `/v1` (`127.0.0.1:17940`) et serveur MCP embarqué (`simplevectorizer-mcp`).
