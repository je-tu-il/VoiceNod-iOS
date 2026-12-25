# VoiceNod pour iPhone

Un hochement de tête avec des lunettes Ray-Ban Meta, vous parlez, un second hochement : la note est dans Obsidian. MetaChess est intégré dans un onglet.

**Télécharger l'app : [VoiceNod.ipa](https://github.com/je-tu-il/VoiceNod-iOS/releases/latest/download/VoiceNod.ipa)** (non signée, iOS 17.2 minimum)

## Où vont les dictées

| Destination | Sans toucher le téléphone |
|---|---|
| Obsidian : note du jour, fichier unique ou une note par dictée | Oui |
| Rappels, avec date reconnue (« demain à 10 h ») | Oui |
| Fichier `VoiceNod.md` dans l'app Fichiers | Oui |
| Presse-papiers | Oui |
| WhatsApp, SMS, Mail, Partager | Non : il faut toucher « Envoyer » |

La destination peut être dictée : « **rappel** appeler Paul demain à 10 h », « **WhatsApp** j'arrive ». Chaque dictée reste aussi dans l'onglet Notes, même si l'envoi échoue.

## Installation

1. Installer `VoiceNod.ipa` avec [Sideloadly](https://sideloadly.io/). Avec un Apple ID gratuit, l'app est à re-signer tous les 7 jours.
2. Sur l'iPhone : Réglages › Général › VPN et gestion de l'appareil › faire confiance à votre Apple ID, puis activer le mode développeur iOS si l'iPhone le demande.

## Premier réglage

1. **Obsidian** : onglet Réglages › *Choisir le dossier du coffre*. Prendre le dossier qui porte le nom du coffre. Tester avec le bouton *Dicter*, sans les lunettes.
2. **Lunettes** : dans l'app Meta AI, Réglages › Informations sur l'app › toucher 5 fois la version, puis activer le mode développeur. Meta demande un [compte développeur vérifié](https://wearables.developer.meta.com/docs/develop/verification/).
3. Dans VoiceNod, onglet **Lunettes** › *Associer dans Meta AI*, puis activer *Mains libres*.
4. Hocher la tête, lire la vitesse maximale, régler le seuil à environ la moitié.

## Si le hochement ne marche pas

L'accès au capteur est expérimental chez Meta, et sa disponibilité sur chaque modèle n'est pas documentée. L'onglet Lunettes affiche l'état exact et un journal à partager. Autres déclencheurs :

- **Tap sur la branche** : SDK Meta, ou *Tap Bluetooth de secours* dans Réglages ;
- **Siri** : « Dicter avec VoiceNod » ;
- **bouton Action** de l'iPhone, via l'app Raccourcis.

## Échecs

Jeu contre Stockfish à la voix, analyse de parties et historique, repris de [MetaChess](https://github.com/je-tu-il/MetaChess). L'onglet *Position* lit une photo d'échiquier avec votre clé API Gemini, puis vous corrigez et analysez. Pour l'entraînement et l'après-partie, pas pendant une partie contre un humain.

## Vie privée

La voix est transcrite sur l'iPhone quand iOS le permet pour la langue choisie, sinon par Apple. Les photos d'échiquier partent chez Google, seulement si vous utilisez cette fonction. La télémétrie du SDK Meta est désactivée.

## Développement

Swift / SwiftUI, projet généré par XcodeGen (`project.yml`). GitHub Actions compile l'IPA, lance les tests et publie la version.

Licence GPLv3 (Stockfish.js est sous GPLv3). Le SDK Meta reste soumis à ses [propres conditions](https://wearables.developer.meta.com/terms).
