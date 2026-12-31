# App Store Metadata — VoiceNod

- **Bundle ID:** `com.jetuil.voicenod`
- **Version:** `1.1.0` (Build `2`)
- **Primary Category:** Productivity
- **Secondary Category:** Utilities
- **Age Rating:** 4+
- **Privacy Nutrition Label:** Data Not Collected

---

## English (en-US)

- **App Name:** VoiceNod — Hands-Free Notes
- **Subtitle (30 chars max):** Voice Capture to Obsidian & More
- **Promotional Text (170 chars max):**
  Capture thoughts hands-free with a head nod on AirPods, Siri Shortcuts, or Action Button. Auto-route notes to Obsidian, Reminders, Messages, Mail, or Markdown.
- **Keywords (100 chars max):**
  obsidian,voice notes,dictation,hands free,airpods,head nod,reminders,markdown,siri,action button,memo
- **Description:**
  VoiceNod turns fleeting ideas into structured notes without lifting a finger. Trigger dictation with a head nod using compatible headphones (AirPods Pro, AirPods Max, AirPods 3/4 via Apple CoreMotion), the iPhone Action Button, Siri Shortcuts, or a single tap.

  **Key Features:**
  - **Hands-Free Head-Nod Trigger:** Native Apple CoreMotion head-nod detection with customizable sensitivity and single/double nod calibration.
  - **Direct Obsidian Integration:** Append directly to your Daily Note (respecting Obsidian's daily-notes folder and date format), a single inbox file, or one Markdown file per dictation—without even opening Obsidian.
  - **Smart Bilingual Voice Routing (FR & EN):** Start your sentence with *"Remind me..."*, *"Obsidian..."*, *"Email..."*, *"Text..."*, or *"WhatsApp..."* (and French equivalents *"Rappel..."*, *"Par mail..."*, *"SMS..."*) to route automatically.
  - **Apple Reminders with Date Detection:** Dictated dates and times automatically schedule due dates and alerts in Apple Reminders.
  - **On-Device & Private:** Prioritizes Apple on-device speech recognition, keeps a safe local history of every dictation, and collects zero personal data.
  - **Works Everywhere:** Compatible with iPhone microphone, AirPods, Bluetooth headsets, and compatible audio smart glasses.

  **VoiceNod Pro (Optional):**
  - Lifetime unlock (€4.99 one-time) or Monthly (€2.99/month) via Apple StoreKit 2.
  - Subscriptions renew automatically unless cancelled at least 24 hours before the end of the current period in your Apple Account Settings.

---

## Français (fr-FR)

- **Nom de l'app :** VoiceNod — Dictée Mains Libres
- **Sous-titre (30 car. max) :** Notes vocales Obsidian & Rappels
- **Texte promotionnel (170 car. max) :**
  Dictez vos idées d'un hochement de tête avec vos AirPods, Siri ou le bouton Action. Classement vocal direct vers Obsidian, Rappels, Messages, Mail ou Markdown.
- **Mots-clés (100 car. max) :**
  obsidian,dictée,notes vocales,mains libres,airpods,rappels,markdown,siri,bouton action,mémo vocal
- **Description :**
  VoiceNod capture vos idées à la voix et les range immédiatement au bon endroit. Démarrez la dictée d'un hochement de tête avec vos écouteurs compatibles (AirPods Pro, Max, 3 et 4 via Apple CoreMotion), le bouton Action de l'iPhone, Siri ou le bouton Dicter.

  **Points forts :**
  - **Déclenchement par hochement de tête :** Détection native Apple CoreMotion avec calibration du seuil et choix entre 1 ou 2 hochements.
  - **Écriture directe dans Obsidian :** Ajoute vos notes dans votre Note du jour (en suivant le dossier et le format configurés dans Obsidian), dans un fichier unique ou dans une note séparée.
  - **Routage vocal bilingue FR / EN :** Commencez par *« Rappel… »*, *« Obsidian… »*, *« WhatsApp… »*, *« SMS… »* ou *« Par mail… »* (ou en anglais *« Remind me… »*, *« Email… »*, *« Text… »*) pour choisir automatiquement la destination.
  - **Rappels Apple intelligents :** Les dates et heures dictées créent automatiquement une échéance et une alerte dans Rappels.
  - **Privé et local :** Reconnaissance vocale sur l'appareil privilégiée, historique local sécurisé et zéro collecte de données.
  - **Universel :** Fonctionne sur iPhone, avec AirPods, casques Bluetooth et écouteurs ou lunettes connectées audio compatibles.

  **VoiceNod Pro (facultatif) :**
  - Déblocage à vie (4,99 € en une fois) ou abonnement mensuel (2,99 €/mois) via Apple StoreKit 2.
  - L'abonnement se renouvelle automatiquement sauf résiliation au moins 24 h avant la fin de la période en cours dans les réglages de votre compte Apple.

---

## App Review Notes

- **Hardware Independence:** VoiceNod works out-of-the-box on any iPhone without external hardware via the main Dictate button, Siri Shortcuts (`DictateIntent`), and the Action Button. Optional head-nod detection uses Apple's built-in `CoreMotion` (`CMHeadphoneMotionManager`) with compatible headphones (AirPods Pro/Max/3/4).
- **No Background Audio Abuse:** No `UIBackgroundModes` are requested; audio and speech recognition run strictly during active user-initiated dictation.
- **Export Compliance:** `ITSAppUsesNonExemptEncryption = false` (no custom encryption).

---

## StoreKit 2 Products & Pricing

| Product ID | Type | Price (EUR) | Description |
| --- | --- | --- | --- |
| `com.jetuil.voicenod.pro.lifetime` | Non-Consumable | €4.99 | VoiceNod Pro — Lifetime |
| `com.jetuil.voicenod.pro.monthly` | Auto-Renewable Subscription | €2.99 / mo | VoiceNod Pro — Monthly |
