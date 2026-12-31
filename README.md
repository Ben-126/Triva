<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="triva_logos/triva-lockup-sombre.png" />
    <img src="triva_logos/triva-lockup-clair.png" alt="Triva" width="344" />
  </picture>
</p>

<h3 align="center">Pose une question. Triva cherche, lit, trie, répond, et montre ses sources.</h3>

<p align="center">
  <a href="https://trivaweb.vercel.app/"><b>Découvrir Triva en film</b></a> ·
  <a href="docs/confidentialite.md"><b>Confidentialité</b></a> ·
  <a href="docs/assistance.md"><b>Aide</b></a>
</p>

Triva est un moteur de recherche IA **privé et natif** pour iPhone, iPad et Mac. Pas de compte, pas de pub, pas de serveur au milieu : l'app parle directement aux services que **toi** tu choisis.

> [!NOTE]
> Triva n'est pas encore sur l'App Store. En attendant, tu peux la construire toi-même avec Xcode.

## Pourquoi Triva

La plupart des assistants de recherche IA passent par le serveur d'une entreprise, qui voit tes questions. Triva fait l'inverse :

- **Aucun compte.** Tu ouvres l'app et tu l'utilises.
- **Aucun serveur intermédiaire.** La recherche et la réponse se font entre ton appareil et les services que tu as choisis.
- **Tu choisis qui traite tes données.** L'app indique où partent tes questions : « Sur l'appareil » n'est affiché que lorsque c'est vrai.

## Choisis ton IA

| Moteur | Où il tourne | Ce qu'il faut |
|---|---|---|
| **Apple Intelligence** | sur ton appareil | un appareil compatible ; gratuit |
| **Modèle local** | sur ton appareil, même hors ligne | télécharger un modèle Qwen3 ; Triva recommande celui qui convient à ta mémoire et à ta puce |
| **Ta propre clé** | chez le fournisseur que tu choisis | une clé API, facturée par ce fournisseur, jamais par Triva |

Fournisseurs reconnus : Anthropic (Claude), OpenAI, Google Gemini, Mistral, DeepSeek, xAI (Grok), Groq, OpenRouter, Perplexity, Together AI, Fireworks AI, Cerebras, ou tout service compatible que tu ajoutes. Ta clé reste dans le Trousseau de ton appareil et ne part que vers son fournisseur.

## Ce que Triva sait faire

**Chercher et répondre**
- Des réponses avec des citations numérotées, qui mènent aux pages consultées
- Trois modes : Rapide, Approfondie, ou Fiable (sources de référence uniquement)
- Des images et des vidéos à la demande, la météo, une calculatrice, des questions de suivi
- Des questions sur tes fichiers (PDF, Word, texte) et tes images
- La voix : dicte ta question, écoute la réponse
- Un fil d'actualités, « Découvrir »
- Sans Internet, Apple Intelligence et les modèles locaux répondent quand même, avec la mention « Hors connexion, sans source »

**Se glisser dans ton appareil**
- Widget, Centre de contrôle et bouton Action
- Dynamic Island et écran verrouillé pendant une recherche
- Siri et Raccourcis, Spotlight, feuille de partage
- Handoff : commence sur un appareil, continue sur un autre
- iPad : barre latérale et plusieurs fenêtres. iPhone Duo : conversation et sources côte à côte
- Mac : barre des menus, raccourcis clavier, et « Rechercher avec Triva » depuis les autres apps

L'app est en français, en anglais et en espagnol. Et si tu lui demandes en français « Pourquoi Triva existe ? », c'est Ben qui répond, pas une IA.

## Comment une réponse se construit

1. **Triva analyse ta question** pour savoir s'il faut chercher, et où : web, travaux scientifiques ou discussions.
2. **Elle cherche des sources**, en passant à la suivante quand l'une ne répond pas :
   1. ta clé de recherche personnelle, si tu en as une (Brave Search, Tavily, Linkup) ;
   2. des instances publiques de SearXNG, un moteur de recherche open source ;
   3. la recherche web de ton fournisseur IA, avec ta propre clé, s'il en propose une (il te la facture) ;
   4. des sources ouvertes : Wikipédia, OpenAlex, arXiv et Marginalia.
3. **Elle lit les pages les plus utiles**, en respectant les sites qui refusent la lecture automatique (`robots.txt`).
4. **Elle rédige la réponse**, affichée au fil de l'eau, avec la liste des sources.

Une IA peut se tromper : chaque réponse qu'elle écrit le rappelle, et les sources sont là pour vérifier.

## Confidentialité

- Aucune télémétrie, aucun pistage.
- L'historique et les favoris sont stockés sur ton appareil. Handoff ne transmet une conversation qu'à tes propres appareils.
- Avant le premier envoi à une IA en ligne, Triva montre ce qui part et chez qui, et demande ton accord.
- Avec une IA en ligne, ta question et le texte de tes fichiers joints partent chez le fournisseur choisi. Une image n'est jamais envoyée : seuls sa description et son texte le sont.
- Pendant une recherche, ta question peut s'afficher sur l'écran verrouillé. Ça se coupe dans les Réglages.
- « Tout effacer » supprime d'un coup l'historique, les favoris, les caches et les copies temporaires.

Tout le détail est dans la [politique de confidentialité](docs/confidentialite.md) ([English](docs/en/privacy.md), [español](docs/es/privacidad.md)).

## Pour les devs

Triva est écrite en **Swift 6** et **SwiftUI**, avec le framework **Foundation Models** d'Apple et **MLX** pour les modèles locaux.

Il faut **Xcode 27** et un appareil ou un simulateur sous **iOS 27, iPadOS 27 ou macOS 27**.

```sh
git clone https://github.com/Ben-126/Triva.git
cd Triva
open Triva.xcodeproj
```

Choisis le schéma `Triva` et ta destination, puis lance. Sur un vrai appareil, sélectionne d'abord ta propre équipe dans *Signing & Capabilities* ; il faudra sans doute aussi changer l'identifiant de l'app. Aucune clé ni aucun serveur n'est nécessaire pour démarrer.

```
Triva/Core/          la logique : IA, recherche, réseau, confidentialité, voix…
Triva/Features/      les écrans
Triva/DesignSystem/  couleurs, formes et composants communs
TrivaWidgets/        widget et activité en direct
TrivaShare/          la feuille de partage
TrivaShared/         le code commun à l'app et à ses extensions
TrivaTests/          les tests
docs/                confidentialité, conditions, aide et licences
```

Les règles visuelles sont dans [DESIGN.md](DESIGN.md).

## Licence

Triva est sous [licence MIT](LICENSE). Voir aussi les [licences et attributions](docs/licences.md), les [conditions d'utilisation](docs/conditions.md) et les [mentions légales](docs/mentions-legales.md).
