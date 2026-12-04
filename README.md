# Coach212

Application de coaching sportif et de nutrition (web + Android) pour un coach qui est aussi nutritionniste.
Un seul code Flutter pour le site web et l'app Android, un backend Cloudflare gratuit.

## Ce que fait l'app (phase 1)

> **Coach IA seul (décembre 2026)** : Coach212 suit désormais chaque client avec le Coach IA. Les clients n'ont plus d'annuaire, de choix de coach ni de code coach : l'espace s'ouvre dès l'inscription (`coach_mode='ia'`), et la migration `0024_coach_ia_seul.sql` a passé tous les clients au Coach IA (l'historique reste dans `coach_links`). L'onglet **Coach** est une **discussion avec le Coach IA** (`api/src/ai_chat.ts`, 40 messages par jour) qui connaît le profil, les cibles, le journal et les séances du client, en français, darija, arabe ou anglais, sans diagnostic médical. Les écrans coach ci-dessous restent dans le code pour le propriétaire.

**Marketplace (clients et coachs)**
- À l'inscription, le client choisit **le Coach IA** (gratuit) ou **un coach humain** dans l'annuaire : photo, note, nombre d'avis, accroche, ville, en ligne/présentiel, spécialités et prix « à partir de ». Filtres et tri (mieux notés, prix). Le code d'invitation du coach reste possible (« J'ai un code »).
- La fiche du coach reprend sa page de vente et ajoute les **avis vérifiés**. « Choisir ce coach » envoie le questionnaire dans « Ma page » du coach (étiquette « Via l'annuaire ») ; en attendant, le Coach IA suit le client. Si le coach accepte, le client est rattaché tout de suite (sans code) et, si la formule choisie existe dans « Paiements », son abonnement est créé.
- Changer de coach ou revenir au Coach IA depuis « Mon compte » : les données restent au client, l'ancien coach n'y a plus accès.
- **Avis** : seul un client suivi au moins 14 jours (ou qui a payé) peut noter, un avis par client et par coach, modifiable, jusqu'à 90 jours après avoir quitté le coach. Invitation à noter après 30 jours. Le coach répond une fois publiquement ; un avis peut être signalé et seul le propriétaire de Coach212 le masque. Classement par moyenne bayésienne, coachs « Nouveau » (moins de 3 avis) mêlés à la liste.
- **Côté coach** : carte « Annuaire Coach212 » dans « Ma page » (visible ou non, ce qui manque : page publiée, une formule avec prix, photo ou logo, abonnement Coach212 actif ou en essai), spécialités, langues, en ligne/présentiel, avis reçus. **Propriétaire** : masquer un coach de l'annuaire, modérer les avis signalés.
- Tant qu'il n'a pas de coach humain, le client suivi par le Coach IA peut choisir un coach à tout moment (« Trouver un coach » en haut de son espace ou dans Mon compte). Une fois la demande acceptée, sa formule est à régler dans « Mon abonnement », **par carte** si le coach a branché le CMI ou relié Stripe (pastille « Paiement par carte » dans l'annuaire), sinon par les moyens indiqués par le coach.
- Commission de Coach212 sur les paiements par carte Stripe (pas sur le CMI, encaissé par le coach) : réglée par le propriétaire dans son tableau de bord (0 % par défaut). Les coachs paient aussi leur abonnement Coach212.

**Client**
- Formulaire d'accueil en 7 étapes : identité, objectif (10 objectifs), santé (maladies, allergies, blessures, médicaments), quotidien (travail, bureau/télétravail, sommeil, Ramadan), sport (niveau, salle/maison, matériel, système d'entraînement, cardio), alimentation (nombre de repas, aliments refusés), résumé.
- **Mode du jour** : bureau, télétravail, jeûne/Ramadan, repos, voyage, avec séance salle/maison/aucune. Tout le reste s'adapte.
- Objectifs du jour : calories (Mifflin-St Jeor), protéines, glucides, lipides, **sel**, **eau**, **pas**, heure de coucher.
- **Plan de repas marocain et halal** : produits vendus au Maroc, grammages ajustés à l'objectif, structure de repas adaptée (jeûne = ftour/snack/shour, reflux = petits repas…), filtres santé (allergies, low-FODMAP, reflux, diabète, hypertension, aliments refusés), remplacement d'un plat, **alternatives aux aliments** (produit introuvable : poulet → dinde, viande hachée, poisson… et l'inverse, quantité recalculée à protéines, glucides ou lipides égaux, seuls les équivalents compatibles avec la santé et les allergies sont proposés, pour un repas ou pour tous les repas ; produits du commerce marocain proposés selon le nutriment principal : skyr, Perly, Raïbi Jamila, lben, Jben, La Vache qui rit Light, thon en boîte, pain au son, belboula, son d'avoine, graines de chia…), **liste de courses automatique** (3 jours, 7 jours ou jusqu'à dimanche, depuis les repas prévus : rangée par rayon avec où acheter, quantités à acheter en poids cru, pièces, pots, boîtes ou litres, prix indicatif au souk ou au supermarché, articles à cocher gardés sur le téléphone, partage WhatsApp ; `app/lib/core/shopping.dart`), photos des plats cherchées sur internet (banques d'images libres).
- Journal alimentaire (base de ~90 aliments marocains).
- **Calories d'après une photo** (« Photo du repas » dans Repas > Journal du jour) : plat, assiette variée, aliment seul (pomme, banane, portion de poulet…) ou boisson. Claude (même clé `ANTHROPIC_API_KEY` et même modèle que le Coach IA) reconnaît chaque aliment, estime la portion en grammes (ml pour une boisson), les calories et les macros. Résultat présenté comme une **estimation** : le client corrige les quantités (tout se recalcule), décoche ce qu'il n'a pas mangé, peut ajouter une précision (« sans huile », « 200 g ») et relancer, puis ajoute au journal (entrées marquées « estimé »). La photo n'est pas gardée ; 30 analyses par client et par jour (`api/src/food_photo.ts`).
- Séance du jour (programme du coach ou généré automatiquement), allégée les jours de jeûne, suivi en direct avec minuteur de repos.
- **Minuteurs de séance** (`app/lib/core/countdown.dart`, `app/lib/services/timer_alerts.dart`, réutilisables) : chrono de la séance avec pause (les pauses ne comptent pas dans la durée), minuteur de repos avec la série suivante annoncée, bip des 3 dernières secondes, clochette et vibration à la fin, notification si l'écran est verrouillé, +15 s et Passer. Les exercices en temps (gainage, échauffement, cardio) ont un bouton ▶ qui coche la série à la fin (durée enregistrée en secondes). Fractionné guidé : « Lancer le fractionné » enchaîne effort et récupération tout seul. L'écran reste allumé pendant la séance.
- **Pendant la séance** : barre de progression (séries et exercices faits) et mode « un exercice à la fois » (bouton plein écran, choix gardé sur le téléphone) avec l'animation de l'exercice en grand, flèches pour naviguer, exercice suivant annoncé et passage automatique quand toutes les séries sont faites.
- **Charges pré-remplies** avec la charge proposée ou la dernière perf ; une charge ou des répétitions changées sur une série suivent sur les séries suivantes pas encore faites (sauf celles modifiées à la main). **Écran de fin de séance** : durée, séries faites, charge totale soulevée, temps d'effort, exercices terminés, records battus et mot du Coach IA (calculé sur le téléphone, `app/lib/core/session_summary.dart`).
- **Cardio pendant la séance** (formulaire d'accueil, étape Sport, ou « Changer » dans l'onglet Séance) : *selon mon objectif* (par défaut : 20 min de cardio modéré en fin de séance pour perte de gras, sèche, endurance), *cardio intense* (échauffement de 5 min, puis fractionné en fin de séance : 30 s de course rapide / 60 s de marche sur tapis à la salle, burpees ou mountain climbers 20 s / 40 s à la maison ; 6, 8 ou 10 répétitions selon le niveau, le temps de récupération suit le minuteur de repos), *cardio modéré* (échauffement de 5 min, puis 20 à 30 min à allure régulière en fin de séance : tapis incliné ou marche rapide) ou *sans cardio*. Le fractionné devient du cardio modéré pendant une grossesse ou une reprise. Les exercices de cardio se remplacent comme les autres (⇄). Le coach voit le choix dans la fiche du client.
- **Exercice de remplacement** : si un appareil manque ou est occupé, bouton ⇄ sur chaque exercice de la « Séance du jour » (avant de démarrer, pour aujourd'hui ou pour toutes les séances) et bouton « Remplacer » pendant la séance. Filtre « Avec mon matériel / Sans matériel » ; à la maison, seulement le matériel déclaré. Chaque exercice à appareil a au moins un remplaçant sans matériel. L'app propose les exercices qui travaillent les mêmes muscles avec le matériel du client (même mouvement d'abord, ex. presse à cuisses → goblet squat ou squat barre, puis mouvement proche), avec leur vidéo. Séries, répétitions et repos sont gardés ; charges, propositions et records suivent l'exercice réellement fait. Option « aussi pour les prochaines séances » (salle sans cet appareil), annulable à tout moment. Le coach voit les remplacements dans la fiche du client et dans l'historique des séances, et peut lui aussi remplacer un exercice par un équivalent dans le programme.
- **Suivi de charge** : poids et répétitions de chaque série, dernière performance affichée, charge proposée (double progression), records détectés en direct (charge max, 1RM estimé, répétitions), courbe par exercice.
- Progrès : courbe du poids + moyenne 7 jours, mensurations, **% de masse grasse US Navy**, photos face/profil/dos avec comparaison avant/après, bilans hebdomadaires.
- **Semaine réussie et invitation des amis** : à la première ouverture à partir du lundi, si la semaine passée (lundi → dimanche) est bien suivie (régularité d'au moins 70/100, journal tenu au moins 4 jours ou au moins une séance faite), un pop-up « Bravo, tu as fait du bon boulot ! » résume ce que le client a fait (séances, nutrition, pas, eau, poids). Au clic sur OK, le pop-up « Invite tes amis » montre son code promo, les jours gagnés et le message à partager (WhatsApp ou copier). Une fois par semaine au plus, gardé sur le téléphone (`app/lib/core/week_bravo.dart`, `app/lib/ui/client/week_bravo.dart`). L'invitation n'est plus dans l'onglet Progrès ; elle reste dans « Mon abonnement ».
- Ajustement automatique des calories en cas de plateau, date d'atteinte de l'objectif estimée, série de jours, badges.
- **Planning de la semaine** (Mon compte > Mon planning de la semaine, ou « Planning » dans l'onglet Séance) : le client indique ses plages libres pour chaque jour (plusieurs par jour, copiables sur la semaine), coche ses jours de séance et choisit la durée (45 min à 1 h 30). L'app place chaque séance dans ces plages, au plus près de son heure préférée (90 min après le ftour pendant le jeûne), **en dehors des prières** (5 min avant à 25 min après l'adhan, prière du vendredi et sermon), et explique quand rien ne tient. Horaires des prières calculés sur place pour la ville du profil (méthode des Habous : fajr 19°, icha 17°, asr chaféite, maghrib + 5 min). **Fuseau horaire de la ville** (Maroc et villes de la diaspora : Paris, Bruxelles, Montréal, Dubaï…) pour les prières, le jeûne et les rappels. Le nombre de jours cochés devient le nombre de séances par semaine (le programme et son système suivent) ; changer ce nombre dans le profil ajuste les jours. Les rappels de séance suivent le créneau. Le coach voit le planning dans la fiche du client (`app/lib/core/schedule.dart`).
- **Respiration & concentration** (tuile « Respirer & se concentrer » de l'onglet Jour, à part des séances physiques ; proposée aussi dans « Comment te sens-tu ? » en cas de stress, mauvaise nuit, maux de tête ou fatigue) : **respiration guidée** avec cercle animé qui gonfle et dégonfle, compte à rebours par phase, numéro du cycle, temps restant, pause, son doux et vibration à chaque changement (réglables) : cohérence cardiaque 5-5, respiration carrée 4-4-4-4, 4-7-8 pour s'endormir, anti-stress 4-6, soupir physiologique, durée au choix (1 à 10 min, en cycles complets). **Méditations guidées** courtes (ancrage 5-4-3-2-1, scan du corps, attention au souffle, avant de dormir) avec bol chantant au début et à la fin, et **minuteur libre**. **Concentration** : compter ses respirations de 1 à 10, fixer un point en notant les distractions, test de réaction (5 essais, record), mémoire des chiffres (record). Minutes de calme du jour, série de jours et 7 derniers jours ; l'écran reste allumé pendant l'exercice. Gardé sur l'appareil (`app/lib/core/mind.dart`, `app/lib/ui/mind/`).
- **Sommeil et récupération** : le client note sa nuit (tuile Sommeil de l'onglet Jour, ou carte « Comment as-tu dormi ? » en haut de la séance) : heures et ressenti de 1 à 5, avec les 7 dernières nuits, la moyenne et la dette de sommeil. Les nuits importées de Health Connect comptent aussi (phases de la montre utilisées pour estimer la qualité si le client ne la note pas). Un score de récupération (heures par rapport à l'objectif, ressenti, dette des 3 nuits d'avant, « mal dormi » signalé) adapte la séance du jour : **nuit courte** = charges proposées -10 %, pas de séries lourdes, 30 s de repos en plus ; **mauvaise nuit** = charges -20 %, une série de moins, fractionné réduit de moitié. Le client peut garder sa séance normale pour la journée ; le coach peut couper la règle (fiche client > Nutrition). Données dans le journal du jour : `sleepHours`, `sleepQuality`, `sleepSource`, `sleepStart`/`sleepEnd`, `sleepDeepMin`/`sleepRemMin`/`sleepLightMin`/`sleepAwakeMin`, `sleepAdjust` (`app/lib/core/recovery.dart`, `app/lib/ui/client/sleep_sheet.dart`).
- **Mode Ramadan** (`app/lib/core/ramadan.dart`, `app/lib/ui/client/ramadan_card.dart`) : dates du mois estimées avec le calendrier hégirien (au Maroc, un jour après l'Arabie saoudite), carte « Le Ramadan approche » une semaine avant et pendant le mois pour activer le mode en un geste, puis « Aïd Moubarak » pour revenir au mode normal (et noter l'Aïd al-Fitr). Les jours de jeûne, l'onglet Jour montre le jour du Ramadan, le compte à rebours jusqu'au ftour ou à la fin du shour, **ma nuit** (ftour, séance, snack, coucher, shour, dernier verre 10 min avant le fajr), l'**eau entre le ftour et le shour** (un quart au ftour, la moitié dans la soirée, un quart au shour), le choix de la **séance avant le ftour** (courte, finie 10 min avant) ou **après le ftour** (1 h 30 après, par défaut) qui place la séance dans le planning, des conseils selon la santé et « Je ne jeûne pas aujourd'hui » (règles, maladie, voyage). Rappels « Ftour dans 20 min » et « Shour » 50 min avant le fajr, dès la veille du premier jour (réglables : « Ftour et shour »).
- **Rappels** eau (concentrés entre ftour et shour pendant le jeûne), entraînement, pesée, coucher : notifications sur Android. Les rappels d'eau suivent ce qui est déjà bu : le reste de l'objectif est réparti sur les heures qui restent (premier rappel au moins 45 min après le dernier verre noté, plusieurs verres par rappel s'il reste beaucoup à boire), et s'arrêtent quand l'objectif est atteint. **Saison** de la ville (`app/lib/core/season.dart`) : en été (juin à septembre) +0,5 L d'objectif (sauf objectif fixé par le coach) et un rappel tous les 200 ml, en hiver un rappel tous les 300 ml, 250 ml le reste de l'année.
- **Capteur cardio Bluetooth pendant la séance** (Android) : bouton « Connecter un capteur cardio » en haut de la séance. Liste tous les appareils Bluetooth à proximité (et ceux déjà reliés au téléphone) ; en touchant un appareil, l'app s'y connecte et affiche ses services, ce qui dit tout de suite s'il expose le **cardio standard (service 0x180D, mesure 0x2A37)**. Si oui, « Utiliser ce capteur » affiche les BPM en direct (zone d'effort selon l'âge, moyenne, max, reconnexion après une coupure) ; moyenne, min et max sont enregistrés avec la séance (`heartRate`) et montrés sur l'écran de fin. Une montre qui ne parle qu'à sa propre app (pas de 0x180D) ne peut pas être branchée directement : passer par Health Connect si son app y envoie le cardio (`app/lib/core/heart_rate.dart`, `app/lib/services/heart_rate_sensor.dart`, `app/lib/ui/client/heart_rate_screen.dart`).
- **Samsung Health via Health Connect** (Android) : pas, calories dépensées, sommeil, poids, séances → bilan du jour avec le vrai déficit. Une fois la synchro automatique activée (Mon compte > Montre et santé, ou bouton ⟳ du sommeil dans l'onglet Jour), tout se remplit seul : toutes les 30 s quand l'app est ouverte, et au premier passage de la journée les **jours manqués (7 au plus)** sont relus. Le **poids de la balance** entre dans la courbe de poids (`weightSource: 'health'` dans les mensurations), sauf si le client s'est pesé à la main ce jour-là. Le **sommeil** est détaillé dans le journal du jour : `sleepHours`, `sleepStart`, `sleepEnd`, phases `sleepDeepMin` / `sleepRemMin` / `sleepLightMin` / `sleepAwakeMin` si la montre les mesure, et `sleepSource` (`health` ou `manual` : une saisie à la main n'est jamais écrasée). « Relire les 7 derniers jours » après avoir autorisé une nouvelle donnée. Logique testée dans `app/lib/services/health_sync_types.dart` (`test/health_sync_test.dart`).
- Messagerie avec le coach.
- **Recommencer à zéro** (Mon compte) : le client efface ses repas (journal et repas cochés « mangé »), ses séances (séries, charges, records), son poids et ses mensurations pour repartir du début. Gardés : compte, abonnement, coach, profil, programme, plan de repas, eau, pas, sommeil, photos, bilans (sans le poids) et messages. Case « Je comprends » puis confirmation finale ; c'est définitif (`POST /me/sport-data/reset`, `api/src/sport_reset.ts`).

**Coach**
- Tableau de bord des clients avec alertes (journal ou bilan en retard, messages non lus), codes d'invitation.
- Fiche client : profil et santé, journal des 14 derniers jours avec score de régularité, progrès, bilans à commenter.
- Nutrition : objectifs personnalisés (ou calcul automatique), ajustement suggéré à appliquer, structure de repas, plats imposés par créneau (avec alerte si incompatible avec la santé du client), note pour le client, aperçu du plan.
- **Système d'entraînement par client** : automatique (selon le nombre de séances), full body, haut / bas du corps, Push / Pull / Legs, Push / Pull / Legs + Bras, ou un muscle par jour, avec jours et durée de séance conseillés. Le client le choisit dans son formulaire d'accueil (modifiable ensuite depuis l'onglet Séance ou son profil) ; le coach voit son choix et peut imposer un autre système. Le programme est regénéré avec les 44 exercices et leurs vidéos ; un client sans programme envoyé suit directement ce choix.
- Entraînement : programme généré depuis le profil, modifiable (séries, reps, repos, exercices), historique des séances, charges et records du client avec une courbe par exercice.
- **Ma page (page de vente)** : page publique à partager (`https://<api>/p/<adresse>`) avec présentation, formules en DH, témoignages et questionnaire d'entrée (objectif, mensurations, niveau, santé, formule, questions du coach). Chaque demande arrive dans l'onglet « Ma page » ; « Accepter » crée le code d'activation et ouvre le message WhatsApp habituel. Brouillon visible seulement par le coach (bouton « Voir »).
- Bibliothèque de plats : création de recettes avec ingrédients en grammes, macros/allergènes/FODMAP calculés, recherche de photo.
- **Abonnements des clients** (onglet Paiements) : formules (prix, durée 1/3/6/12 mois), abonnement par client avec prix personnalisé, paiements marqués à la main (virement, espèces, chèque), paiements déclarés par le client à confirmer, historique et annulation d'une saisie, relance dans la messagerie et sur WhatsApp, revenu mensuel et encaissé du mois.
  - Échéance : bandeau côté client 3 jours avant, tolérance réglable (3 jours par défaut), puis **accès coupé** (le client garde la messagerie et la page « Mon abonnement », ses données sont gardées). Le coach peut aussi suspendre ou réactiver à la main, ou retirer l'abonnement (accès libre). Un client sans abonnement n'est jamais bloqué.
  - Relances automatiques chaque jour à 9 h (heure du Maroc) via la tâche planifiée du Worker (`[triggers]` dans `wrangler.toml`) : une seule par étape et par échéance.
  - **Paiement par carte (Stripe Connect)**, en plus des moyens manuels : Coach212 encaisse par Stripe Checkout, garde sa commission et Stripe reverse le reste au coach (qui relie son compte Stripe dans l'onglet Paiements) ; l'abonnement est prolongé tout seul (voir « Paiement par carte avec Stripe » plus bas). Tout paiement passe par `applyPayment` (`api/src/billing.ts`) ; une autre passerelle (CMI…) suivrait le même chemin.
  - **Paiement par carte CMI** pour les coachs au Maroc (en dirhams) : le coach saisit les identifiants marchand de son contrat CMI dans l'onglet Paiements, ses clients paient sur la page 3D Secure du CMI (voir « Paiement par carte avec le CMI » plus bas).

**Identifiants et connexion** (tous les comptes : propriétaire, coachs, clients)
- Mon compte > Identifiants : changer son **nom**, son **email** (confirmé par le mot de passe actuel) et son **mot de passe**. Un nouveau mot de passe déconnecte les autres appareils (`users.session_version`, vérifié à chaque requête) ; celui-ci reste connecté. Le propriétaire reconnu par `ADMIN_EMAILS` qui change d'email garde ses droits (`is_admin` posé sur son compte).
- Rester connecté : la session dure 30 jours et se renouvelle à chaque ouverture. Les champs de connexion sont reconnus par le gestionnaire de mots de passe (Google, Samsung, navigateur), qui propose d'enregistrer puis de remplir l'email et le mot de passe. Après une connexion par mot de passe, l'app propose une fois l'empreinte / le visage (Android) ou une passkey (navigateur).
- **Mot de passe oublié**, sans service d'email : « Mot de passe oublié ? » prévient le coach du client (le propriétaire pour un coach ou un client du Coach IA, avec une notification Android). Il envoie en un geste, par WhatsApp, un code à usage unique valable 24 h (annulé après 5 essais ratés) ; le coach peut aussi en envoyer un depuis la fiche du client (icône cadenas). Chacun peut créer dans Mon compte un **code de secours** personnel, à usage unique, qui remplace le mot de passe sans l'aide de personne.

**Suppression du compte** (Mon compte > Supprimer mon compte, mot de passe demandé ; exigé par Google Play, loi 09-08 / RGPD)
- Effacé tout de suite et pour de bon : profil et santé, journal, mesures, photos (D1 et R2), séances, plans, messages et vocaux (des deux côtés), passkeys, alertes, analyses du Coach IA, demandes et codes d'invitation. Pour un coach en plus : page de vente, plats, modèles, formules, réglages de paiement, fiche annuaire, logo, avis reçus ; Stripe est délié (le compte Stripe reste au coach) et les identifiants CMI sont effacés.
- Client suivi par un coach : le coach voit un avis « X a supprimé son compte », l'abonnement est retiré, un paiement déclaré en attente est annulé, un paiement par carte ouvert est fermé (chez Stripe, ou lien CMI désactivé).
- Coach avec des clients : chaque client passe au Coach IA avec toutes ses données et son programme, et voit un avis l'invitant à choisir un autre coach.
- Gardé sans rien de personnel : les paiements déjà encaissés (comptabilité du coach) et les avis laissés (signés « Client »). La ligne du compte reste vide (email remplacé, nom vide, connexion impossible) et l'email peut resservir.
- Le compte propriétaire de Coach212 ne se supprime pas depuis l'app. Page publique pour la fiche Google Play (« URL de suppression du compte ») : `https://<api>/suppression-compte`.

> Les adaptations santé ne remplacent pas l'avis d'un médecin. Les horaires du jeûne et des prières sont estimés (méthode des Habous : fajr 19°, icha 17°, maghrib + 5 min) : à vérifier avec le calendrier officiel.

## Identité visuelle

Logo : un bras contracté avec « 212 » dans le biceps, blanc sur **Rouge Atlas**. Palette : Rouge Atlas `#E5383B`, Encre `#121826`, Sable `#F6F1EA`, Safran `#F4A51C`, Menthe `#2BB673` (thème clair et sombre dans `app/lib/ui/common.dart`).
Tout part de `tool/brand/brand.mjs` : `node tool/brand/generate.mjs` régénère l'icône Android (adaptative, monochrome), l'icône de notification, l'écran de démarrage, le favicon, les icônes PWA, le logo de l'app et celui de la page de vente. La marque Coach212 est celle de la plateforme ; chaque coach garde son nom, son logo et sa couleur d'accent pour ses clients.

## Structure

```
api/   Cloudflare Worker (Hono) + D1 (base de données et photos ; R2 en option)
app/   Application Flutter (web + Android)
  lib/core/      calculs, aliments, plats, planificateur, entraînement (testés)
  lib/services/  API, Health Connect, notifications
  lib/ui/        écrans client et coach
```

## Mise en ligne gratuite sur Cloudflare (une seule fois)

1. Créer un compte sur https://dash.cloudflare.com (gratuit).
2. Sur ton ordinateur, dans `api/` :
   ```bash
   npm install
   npx wrangler login
   npx wrangler d1 create coach212          # copier l'id affiché dans api/wrangler.toml (database_id)
   npx wrangler secret put JWT_SECRET         # une longue chaîne aléatoire
   npx wrangler secret put COACH_SIGNUP_CODE  # le code secret pour créer le compte coach
   ```
   Les photos sont stockées dans D1 (aucune carte bancaire nécessaire, 5 Go gratuits).
   Option : créer un bucket R2 `coach212-photos` et décommenter son bloc dans `wrangler.toml`.
3. Dans GitHub, **Settings > Secrets and variables > Actions** :
   - secrets `CLOUDFLARE_API_TOKEN` (jeton avec droits Workers, D1, R2, Pages) et `CLOUDFLARE_ACCOUNT_ID` ;
   - variable `API_URL` = l'adresse du Worker (ex. `https://coach212-api.<sous-domaine>.workers.dev`).
4. Chaque push sur `main` lance les tests, déploie l'API, publie le site sur Cloudflare Pages (`https://coach212.pages.dev`) et produit l'APK Android (onglet **Actions**, artefact `coach212-android`).
5. Optionnel : `npx wrangler secret put PEXELS_KEY` (clé gratuite sur pexels.com) pour plus de photos de plats.
6. Scan de produits (API Limpide) : ajouter `coach212:<clé>` au secret `API_KEYS` du Worker Limpide, puis dans `api/` : `npx wrangler secret put LIMPIDE_API_KEY` (ou tableau de bord Cloudflare > Workers & Pages > `coach212-api` > Settings > Variables and Secrets > type Secret). La clé reste dans le Worker, jamais dans l'app ni dans le dépôt. Le Worker appelle Limpide par la liaison de service `LIMPIDE` (`wrangler.toml`), car Cloudflare bloque un appel direct entre deux Workers du même compte (erreur 1042).

## Mises à jour de l'app Android (avant le Play Store, temporaire)

L'app Android vérifie elle-même s'il existe un APK plus récent et propose **« Mettre à jour »** : à l'ouverture et au retour dans l'app (au plus toutes les 3 h), et dans **Mon compte > Version** (« Rechercher une mise à jour »). Le bouton télécharge l'APK avec la progression puis ouvre l'installeur Android ; la première fois, Android demande d'autoriser l'installation depuis Coach212. « Plus tard » ne repropose pas la même version pendant 24 h. Les données restent sur le compte.

- L'APK installé connaît son numéro (`--dart-define=APP_BUILD=<numéro du workflow>`, mis par `deploy.yml`) ; un build local (0) ne cherche jamais de mise à jour.
- Le dépôt est privé : le téléphone ne lit pas GitHub. L'API lit la dernière release (`GET /app/android/latest`, cache 5 min) avec un jeton en lecture seule et redirige le téléchargement vers le lien signé de GitHub (`GET /app/android/apk`) : le jeton ne quitte jamais le serveur (`api/src/app_update.ts`).
- **Mise en place, une seule fois** : créer un jeton GitHub *fine-grained* (github.com > Settings > Developer settings > Fine-grained tokens), accès au seul dépôt `coach212`, permission **Contents : Read-only**, puis l'ajouter dans les secrets du dépôt sous le nom `RELEASES_TOKEN`. Le déploiement le copie dans l'API (`GITHUB_RELEASES_TOKEN`). Sans lui, rien n'est proposé.
- Seuls les APK construits après cette version savent se mettre à jour : installer une dernière fois l'APK à la main.

**Couper** (passage au Play Store / App Store) : `APP_SELF_UPDATE = "off"` dans `[vars]` de `api/wrangler.toml` (plus rien n'est proposé, même aux anciens APK), et construire l'app avec `--dart-define=SELF_UPDATE=false`. **Retirer** le code ensuite : `app/lib/core/app_update.dart`, `app/lib/services/app_update.dart`, `app/lib/services/apk_installer*.dart`, `app/lib/ui/app_update.dart` (et leurs appels dans `main.dart` et `settings_screen.dart`), le canal `coach212/app_update` de `MainActivity.kt`, `UpdateFileProvider.kt`, `res/xml/update_paths.xml`, le `<provider>` et la permission `REQUEST_INSTALL_PACKAGES` du manifeste (le Play Store la refuse), `api/src/app_update.ts` et l'étape « Jeton des releases » de `deploy.yml`.

## Développement local

```bash
# API
cd api && npm install
printf 'JWT_SECRET=dev\nCOACH_SIGNUP_CODE=COACH212\n' > .dev.vars
npm run db:migrate:local && npm run dev        # http://localhost:8787
npm test

# App
cd app && flutter pub get
flutter run -d chrome --dart-define=API_URL=http://localhost:8787
flutter test
```

Premier lancement : créer le compte coach (onglet « Coach », code `COACH_SIGNUP_CODE`), générer un code d'invitation, puis créer un compte client avec ce code.

## Vidéos courtes anatomiques (YouTube Shorts)

Chaque exercice peut avoir un Short de 60 s maximum avec une animation 3D des muscles. L'app le lit en vertical dans le lecteur intégré, à la place de la vidéo de démonstration par défaut (la vidéo choisie par le coach reste prioritaire). Les exercices sans Short gardent leur vidéo actuelle.

1. Créer une clé « YouTube Data API v3 » (Google Cloud Console > API et services > Bibliothèque > YouTube Data API v3 > Activer, puis Identifiants > Créer une clé API).
2. À la racine du dépôt : `cp .env.example .env`, puis remplir la ligne `YOUTUBE_API_KEY=ta_clé`. Le fichier `.env` est ignoré par git.
3. Lancer la recherche (Node 22, aucune installation) :
   ```bash
   node tool/shorts/find_shorts.mjs            # écrit tool/shorts/exercise_shorts.json
   node tool/shorts/find_shorts.mjs --apply    # écrit aussi app/lib/core/exercise_shorts.dart (utilisé par l'app)
   node tool/shorts/find_shorts.mjs --only squat,dc_barre --apply   # quelques exercices seulement
   ```
   La liste des exercices (avec leur nom anglais) est dans `tool/shorts/exercises.json`.
   Sans ordinateur : ajouter le secret `YOUTUBE_API_KEY` dans GitHub (Settings > Secrets and variables > Actions), puis onglet **Actions > Shorts anatomiques > Run workflow** ; les fichiers sont dans l'artefact `shorts`.
4. Relire le JSON (titre et chaîne de chaque vidéo), puis committer `exercise_shorts.json` et `exercise_shorts.dart`.
   Une vidéo qui ne convient pas : mettre son `youtube_video_id` à `null`, ajouter son id dans `rejected_ids` de l'exercice, puis relancer. Les exercices qui ont déjà une vidéo ne sont pas recherchés à nouveau (`--refresh` pour tout refaire). Lancer le workflow une seule fois à la fois.

Règles appliquées : trois requêtes par ordre de priorité (`<exercice> 3d muscle anatomy animation shorts`, puis `muscle activation 3d animation`, puis `anatomy in motion`), filtres API `videoDuration=short` et `videoEmbeddable=true`, puis 60 s maximum, vidéo publique et intégrable, pas de compilations (« Top 10… »), de vlogs ni de routines, nom complet de l'exercice dans le titre (variantes comme « pistol squat » écartées, comparaisons et « erreurs à éviter » pénalisées), 5 à 60 s, une même vidéo pour un seul exercice, indices d'animation (3D, anatomy, animation, muscles worked) obligatoires sauf pour les chaînes prioritaires (Exercise Corrector, Muscle & Motion, FitToon Gym / Workout Express) qui passent en tête.
Quota gratuit : 10 000 unités par jour, une recherche coûte 100 unités. Le script s'arrête à la première requête qui donne un bon résultat, garde les réponses en cache (`tool/shorts/.cache/`) et reprend là où il s'est arrêté si le quota est épuisé.

## Coach IA (bilan du vendredi : nutrition et charges)

Le coach IA (API Claude) agit comme un coach expert en préparation physique, musculation et nutrition sportive, pour des clients musulmans qui mangent **uniquement halal** (pas de porc ni d'alcool, gélatine halal ; jeûne du Ramadan pris en compte). Il respecte les allergies, intolérances et problèmes de santé du profil et ne fait jamais de diagnostic.

- **Bilan du vendredi** : chaque vendredi vers 10 h, le client reçoit un rappel (notification, à couper dans l'onglet Jour) et une carte « C'est l'heure du bilan » jusqu'à ce qu'il l'envoie. Le bilan demande les **4 photos** (face, dos, profil droit, profil gauche), le **poids** et le **tour de taille** (autres mensurations conseillées) et le ressenti de la semaine.
- **Analyse** : dès le bilan envoyé, l'IA compare avec la semaine d'avant (pesées, mensurations, journal, séances, photos) et met à jour **la nutrition** (calories, macros, repas) **et les charges d'entraînement** selon la surcharge progressive adaptée à l'objectif (force, prise de muscle, perte de gras, endurance, santé), avec décharge si besoin. Les charges proposées s'affichent dans la séance suivante (« Fixé par ton coach IA »). Rattrapage automatique le dimanche pour ceux qui n'ont pas envoyé leur bilan.
- **Repas qui suivent les cibles** : le plan de repas est recalculé avec les nouvelles cibles. Les portions visent les calories **et les protéines** (les aliments riches en protéines montent, le reste compense ; un repas sans aliment protéiné passe sa part aux autres repas). L'IA peut aussi **ajouter des aliments précis** (4 au plus, 450 kcal en tout) pour les protéines ou un micronutriment (fer, calcium, fibres, magnésium, vitamine C, oméga-3…), choisis d'après les aliments notés dans le journal : par exemple 150 g de skyr au goûter, ou une orange au petit-déjeuner. Ces ajouts sont placés dans le bon repas, avec leur raison, et leurs calories sont prises sur le reste du repas. Aucun aliment allergène, refusé ou incompatible avec la santé du client n'est ajouté, et rien pour les protéines en cas de maladie rénale.
- **Photos et % de masse grasse** : le client donne (ou refuse) son accord une fois, avec les conseils pour des photos comparables (même lumière, même moment, même pose) ; il peut changer d'avis dans la carte « Mon coach IA ». Avec accord, l'IA reçoit les photos de la semaine et de la semaine d'avant (sans nom) et donne une **estimation visuelle approximative** du % de masse grasse (fourchette), utile surtout pour la tendance. Sans accord, aucune photo n'est envoyée.
- **Qui est suivi** : un client sans coach humain l'est toujours ; un coach humain peut l'activer pour chacun de ses clients (fiche client > Nutrition > « Ajuster le plan automatiquement chaque semaine »).
- **Historique visible** : chaque analyse est gardée (cibles et charges changées, % de masse grasse estimé, comparaison des photos, raison, message au client, garde-fous). Le client la voit dans Progrès, le coach dans l'onglet Nutrition. Le dernier ajustement peut être annulé (cibles et charges d'avant remises), par le coach ou par le client s'il n'a pas de coach.
- **Garde-fous nutrition** (codés dans `api/src/ai_coach.ts`, ils passent après l'IA) : 250 kcal de changement maximum par semaine, plancher (1500 kcal homme, 1200 femme, et 90 % du métabolisme de base) et plafond (125 % de la dépense), pas de baisse si la perte dépasse 1,5 % par semaine, aucun déficit pendant la grossesse, protéines entre 1,2 et 2,5 g/kg et jamais augmentées en cas de maladie rénale, lipides entre 20 et 40 % des calories, glucides au moins 50 g et 40 % maximum en cas de diabète ou SOPK, structure de repas compatible avec le reflux ou le diabète. Pas d'analyse (et pas d'appel à l'IA) si le client a signalé de la fièvre, une douleur ou un état « fort » cette semaine, ou s'il a moins de 2 pesées sur 14 jours.
- **Garde-fous charges** : seulement les exercices faits ces 4 dernières semaines, hausse limitée à +5 kg (polyarticulaire) ou +2 kg (isolation), ou 10 % de la dernière charge, baisse limitée à -30 %, poids du corps en répétitions, aucune hausse pendant la grossesse.
- **Brancher la clé** : créer une clé sur https://console.anthropic.com (Settings > API Keys), puis dans `api/` : `npx wrangler secret put ANTHROPIC_API_KEY` (ou tableau de bord Cloudflare > Workers & Pages > `coach212-api` > Settings > Variables and Secrets > type Secret). Sans clé, rien n'est analysé et l'app l'indique au coach. Modèle : `claude-opus-5-5` par défaut, modifiable avec la variable `AI_MODEL`. Coût indicatif : quelques centimes par client et par semaine (un peu plus avec les photos).

## Paiement par carte avec Stripe (facultatif)

Les clients d'un coach qui a relié son compte Stripe peuvent payer leur formule par carte dans l'app (« Mon abonnement »). Le paiement arrive **sur le compte Stripe de Coach212** (Stripe Connect, « destination charges ») : Stripe garde la commission de Coach212 et verse automatiquement le reste sur le compte Stripe Express du coach, puis sur son compte bancaire. Les frais Stripe sont pris sur la part de Coach212. La commission se règle dans l'app : tableau de bord propriétaire > « Commission Coach212 » (0 % par défaut, 30 % max. ; à défaut, variable `PLATFORM_FEE_PERCENT`). Le webhook confirme le paiement : l'abonnement est prolongé, l'accès revient, le client et le coach reçoivent un message. Virement, Cashplus, espèces et « J'ai payé » restent possibles. Sans clé Stripe, rien ne change dans l'app.

**À savoir avant de commencer** : Stripe n'ouvre pas de compte pour une entreprise basée au Maroc. Il faut une société dans un pays pris en charge (France, Espagne, Émirats arabes unis, États-Unis…) pour le compte plateforme de Coach212, et chaque coach qui veut la carte doit aussi avoir une entreprise dans un de ces pays. Les coachs installés au Maroc gardent les moyens manuels.

1. **Compte plateforme** : créer le compte Stripe de Coach212 (https://dashboard.stripe.com/register) au nom de la société, puis **Connect > Commencer** et choisir « Plateforme » : Coach212 encaisse les paiements et reverse aux coachs (comptes « Express », inscription hébergée par Stripe). Remplir le profil de la plateforme demandé par Stripe.
2. **Clé secrète** : Développeurs > Clés API > clé secrète (`sk_test_…` pour essayer, `sk_live_…` pour de vrai). Dans `api/` : `npx wrangler secret put STRIPE_SECRET_KEY` (ou tableau de bord Cloudflare > Workers & Pages > `coach212-api` > Settings > Variables and Secrets > type Secret). La clé reste dans le Worker, jamais dans l'app ni dans le dépôt.
3. **Webhooks** (Développeurs > Webhooks > Ajouter une destination), tous deux vers `https://<api>/stripe/webhook` :
   - **Événements de votre compte** : `checkout.session.completed`, `checkout.session.async_payment_succeeded`, `checkout.session.async_payment_failed`, `checkout.session.expired` (confirmation des paiements) ;
   - **Événements des comptes connectés** : `account.updated` (compte du coach validé).
   Copier les deux secrets de signature (`whsec_…`) et les enregistrer ensemble, séparés par une virgule : `npx wrangler secret put STRIPE_WEBHOOK_SECRET` puis coller `whsec_aaa,whsec_bbb`.
4. Optionnel : variable `APP_URL` (adresse du site) pour le lien « Retourne dans Coach212 » après un paiement . La commission se règle ensuite dans l'app (tableau de bord propriétaire).
5. **Côté coach** : onglet Paiements > « Relier mon compte Stripe » (le bouton est visible avant l'activation, grisé avec une explication), choix du pays de son entreprise, puis inscription sur Stripe (identité, IBAN…). Dès que Stripe a validé le compte, la carte « Paiement par carte actif » apparaît et ses clients voient « Payer … par carte ».
6. Tester en mode test avec la carte `4242 4242 4242 4242` avant de passer aux clés `sk_live_…` (il faut alors refaire le webhook en mode live).

## Paiement par carte avec le CMI (coachs au Maroc, facultatif)

Stripe n'ouvre pas de compte au Maroc : les coachs marocains passent par le **CMI** (Centre Monétique Interbancaire), la passerelle des banques marocaines. Chaque coach signe son propre contrat avec sa banque ; l'argent arrive sur **son** compte bancaire, la banque prend sa commission, Coach212 ne touche rien.

Comment ça marche (`api/src/cmi.ts`) :
- Le coach saisit son **identifiant marchand** (Client ID) et sa **clé de hachage** (store key) dans l'onglet Paiements > « Brancher le CMI ». La clé est chiffrée (AES-256-GCM) avec le secret `CMI_ENCRYPTION_KEY` du Worker : jamais en clair en base, jamais renvoyée à l'app.
- **Mode test** : les identifiants de test pointent sur `testpayment.cmi.co.ma`. Le coach fait un « Paiement d'essai » de 10 DH avec une carte de test du CMI ; aucun abonnement n'est touché et ses clients ne voient pas encore la carte.
- **Production** : le coach saisit ses identifiants de production en mode Production (`payment.cmi.co.ma`). Ses clients voient « Payer … par carte » dans « Mon abonnement » (formules en MAD). Si le coach a aussi Stripe, le CMI passe en premier pour les formules en dirhams.
- Le client est envoyé sur la page de paiement du CMI (formulaire signé, modèle « 3D Pay Hosting », hash SHA-512 `ver3`). Le CMI appelle ensuite `https://<api>/cmi/callback` de serveur à serveur : le hash est vérifié avec la clé du coach, ainsi que l'identifiant marchand et le montant, puis l'abonnement est prolongé par `applyPayment` (une seule fois, même si le CMI rappelle). La réponse `ACTION=POSTAUTH` demande au CMI d'encaisser ; un paiement refusé, ou un client qui n'a plus d'abonnement, n'est pas encaissé.

Mise en route :
1. **Secret `CMI_ENCRYPTION_KEY`** : tableau de bord Cloudflare (marche aussi depuis le navigateur du téléphone) > Workers & Pages > `coach212-api` > Settings > Variables and Secrets > Add > type **Secret**, nom `CMI_ENCRYPTION_KEY`, valeur : une chaîne aléatoire d'au moins 32 caractères (par exemple un mot de passe généré par le gestionnaire de mots de passe du téléphone, 40 caractères ou plus). Ou en ligne de commande dans `api/` : `npx wrangler secret put CMI_ENCRYPTION_KEY`. **Ne jamais la changer ni la perdre** : les clés déjà enregistrées par les coachs ne pourraient plus être lues (ils devraient les ressaisir).
2. La migration `0017_cmi.sql` est appliquée automatiquement par le déploiement de `main` (`.github/workflows/deploy.yml`).
3. Côté coach : demander le contrat à sa banque (guide dans l'app : menu ⋮ de la carte CMI > « Comment obtenir un contrat CMI »), saisir les identifiants de test, faire le paiement d'essai, puis passer en production.

À vérifier pendant la phase de test avec le CMI : que l'adresse de callback `https://<api>/cmi/callback` est bien acceptée pour le compte marchand, et que la réponse `ACTION=POSTAUTH` encaisse bien la pré-autorisation (`TranType=PreAuth`), comme dans le kit d'intégration du CMI.

## Réglages de la plateforme et abonnement Coach212 payé par carte

Le propriétaire ouvre **Tableau de bord Coach212 > Réglages de la plateforme** (icône réglages en haut, ou la carte Stripe du tableau de bord) :
- **Argent encaissé** : abonnements des coachs payés par carte (ce mois, total, derniers paiements) et commission prélevée sur les paiements des clients. Les paiements de test ne comptent pas.
- **Commission** (0 à 30 %) et **prix des formules** Solo et Pro (MAD par mois), modifiables sans redéployer.
- **Stripe** : clé présente et son mode (test ou production), webhook, coachs reliés, adresse du webhook à copier, bouton « Vérifier mon compte Stripe » (paiements, virements, compte bancaire). L'IBAN se règle chez Stripe (Paramètres > Virements).
- **CMI** : secret de chiffrement présent, coachs branchés, adresse de callback à copier, et **contrat marchand de Coach212** (identifiant et clé de hachage, chiffrée, mode test ou production).

Côté coach, **Mon compte > Mon abonnement Coach212** propose de payer Solo ou Pro, pour 1 ou 12 mois :
- par **CMI** (contrat de Coach212, page 3D Secure, callback `https://<api>/cmi/plateforme/callback`) ;
- par **Stripe** (Checkout sur le compte plateforme, confirmé par le même webhook `https://<api>/stripe/webhook`, événements `checkout.session.*` du compte).
Une fois le paiement confirmé, l'abonnement passe actif jusqu'à la nouvelle échéance (un paiement en avance s'ajoute à l'échéance en cours) et le coach reçoit un avis.
Avec une clé Stripe de test ou un CMI en mode test, **seul le propriétaire** voit le paiement (pour essayer) : aucun coach ne peut s'activer avec une carte de test.

## Prochaines étapes prévues
- Autres fonctions IA (même clé API Anthropic) : calories depuis une photo d'assiette, plans générés, résumés des bilans, assistant client.
- Rapport PDF mensuel, mode hors ligne, arabe et anglais.

## Nouveautés v0.2

- Nouveau design : thème moderne, mode sombre (Mon compte > Apparence), anneaux de progression, tableau de bord coach.
- Photo de visage : le client l'ajoute à l'accueil ou dans « Mon compte » ; le coach peut aussi la changer depuis la fiche client.
- Empreinte / visage :
  - app Android : déverrouillage biométrique du téléphone (Mon compte > Connexion rapide) ;
  - site web : passkeys (Windows Hello, Touch ID, empreinte du téléphone). Le domaine est réglé par `RP_ID` dans `api/wrangler.toml`.
- Pas synchronisés automatiquement depuis Samsung Health / Health Connect (ouverture de l'app puis toutes les 5 minutes).

## Multi-coachs (SaaS)

- Chaque coach a son espace isolé (ses clients, plans, plats, messages) et sa **marque** : nom de l'activité, logo et couleur d'accent, que ses clients voient dans leur app (Mon compte > Ma marque).
- **Inscription coach ouverte** : 14 jours d'essai gratuit, sans code ni carte. L'ancien code `COACH_SIGNUP_CODE` reste accepté par l'API et donne un compte actif tout de suite.
- **Abonnement Coach212** par coach (sans paiement réel pour l'instant) : formules essai, fondateur (offert), solo (299 MAD), pro (599 MAD). Essai terminé, abonnement expiré ou compte suspendu : les clients gardent l'accès, mais le coach ne peut plus inviter de nouveaux clients.
- **Tableau de bord isolé** : `https://coach212.pages.dev/admin/`, une page à part (comme la page de vente), sans lien depuis l'app. Connexion réservée aux emails de `ADMIN_EMAILS` (ou aux comptes `is_admin`) ; un email de la liste sans compte peut le créer depuis cette page. Vue d'ensemble, utilisateurs (bloquer, débloquer, supprimer définitivement en retapant l'email), coût de l'IA (plafond, modèles), paiements, et la liste des comptes propriétaires et fondateurs pour retirer un ancien compte. Le compte connecté reçoit `is_admin` et le badge « Fondateur · Admin » dans Mon compte. L'adresse de l'API est écrite dans la page au déploiement (`__API_URL__`) ; en local : `/admin/?api=http://localhost:8787`.
- **Tableau de bord propriétaire** (super-admin) : tous les coachs, leurs chiffres (clients, clients actifs, invitations, messages), le revenu mensuel estimé, et la gestion des abonnements (activer 1 mois ou 1 an, prolonger l'essai, offrir, suspendre). Aucune donnée de santé des clients n'y est visible.
- Super-admin : le premier coach inscrit (migration `0010`), ou les emails listés dans la variable `ADMIN_EMAILS` du Worker.
