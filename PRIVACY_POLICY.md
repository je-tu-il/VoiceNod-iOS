# Privacy Policy — VoiceNod

**Last updated:** 2026  
**Bundle Identifier:** `com.jetuil.voicenod`  
**Contact:** support@jetuil.app

---

## English

### 1. Zero Data Collection
VoiceNod is a privacy-first hands-free voice capture app. **We do not collect, store on external servers, sell, or share any personal data.** VoiceNod contains zero analytics SDKs and zero advertising/tracking frameworks (`NSPrivacyTracking = false`, `NSPrivacyCollectedDataTypes = []`).

### 2. Permissions & On-Device Processing
- **Microphone (`NSMicrophoneUsageDescription`):** Activated solely while you are actively dictating. No audio is recorded when dictation is stopped.
- **Speech Recognition (`NSSpeechRecognitionUsageDescription`):** VoiceNod prioritizes Apple's on-device speech recognition (`requiresOnDeviceRecognition`) whenever supported by your device and chosen language.
- **Motion & Fitness (`NSMotionUsageDescription`):** Uses Apple's `CMHeadphoneMotionManager` (CoreMotion) strictly in memory while Hands-Free mode is enabled to detect head nods on compatible headphones (such as AirPods Pro, AirPods Max, AirPods 3/4). Motion samples are never saved to disk or transmitted.
- **Reminders (`NSRemindersFullAccessUsageDescription`):** Used only when you route a dictated note to Apple Reminders.
- **Local Files & Obsidian Vault:** Access to your selected Obsidian folder uses iOS security-scoped bookmarks solely to append your dictated Markdown notes locally.
- **UserDefaults (`CA92.1`):** Stores local user preferences (destination, language, nod sensitivity threshold, Obsidian folder bookmark).

### 3. In-App Purchases
Optional VoiceNod Pro purchases (`com.jetuil.voicenod.pro.lifetime` and `com.jetuil.voicenod.pro.monthly`) are handled exclusively by Apple via StoreKit 2. We never see your payment credentials.

---

## Français

### 1. Zéro collecte de données
VoiceNod est une application de dictée vocale mains libres respectueuse de votre vie privée. **Nous ne collectons, ne transmettons et ne vendons aucune donnée personnelle.** Aucun SDK d'analyse ni aucun traceur publicitaire n'est présent (`NSPrivacyTracking = false`, `NSPrivacyCollectedDataTypes = []`).

### 2. Autorisations et traitement local
- **Microphone :** Activé uniquement pendant une dictée en cours. Aucun enregistrement audio n'est effectué hors dictée.
- **Reconnaissance vocale :** VoiceNod privilégie la reconnaissance vocale sur l'appareil (on-device) dès que votre iPhone et la langue sélectionnée le permettent.
- **Mouvement (CoreMotion) :** Utilise `CMHeadphoneMotionManager` uniquement en mémoire lorsque le mode Mains libres est activé, pour détecter un hochement de tête sur les écouteurs compatibles (AirPods Pro, Max, 3, 4). Aucune donnée de mouvement n'est enregistrée ni transmise.
- **Rappels et Coffre Obsidian :** Utilisés uniquement lorsque vous choisissez d'y envoyer vos notes dictées.
- **UserDefaults (`CA92.1`) :** Conserve uniquement vos réglages locaux (destination, langue, seuil de hochement, signet du dossier Obsidian).

### 3. Achats intégrés
Les achats facultatifs VoiceNod Pro sont gérés exclusivement par Apple via StoreKit 2.
