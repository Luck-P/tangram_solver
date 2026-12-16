#set heading(numbering: (..nums) => {
  let n = nums.pos()
  if n.len() == 1 {
    numbering("1.", ..n)
  } else {
    numbering("1.1", ..n)
  }
})

#let nbrg(doc) = {
  set page(
    numbering: "1",
    number-align: center
  )
  doc
}

#let gl = line(length: 100%, stroke: 0.5pt + gray) 

#let fgl = {
  v(3pt)
  line(length: 100%, stroke: 1.5pt + gray)
  v(1em)
}

#let mgl = {
  v(2pt)
  line(length: 100%, stroke: 0.75pt + gray) 
  v(0.5em)
}

/*#let bt1(body) = {
  show heading.where(level: 1): set text(size: 20pt)
  body
}*/
#let mtitle(body) = {
  block(width: 100%, below: 1em)[
    #text(size: 20pt, weight: "bold", body)
  ]
}

#let wallquote(content) = block(
  stroke: (left: 3pt + gray.lighten(50%)),
  fill: luma(240),
  inset: (left: 1em, rest: 0.6em),
  width: 100%,
  radius: (right: 4pt), // Optional: rounds the right corners
  content
)

#let qbg(content) = {
  box(
    fill: luma(240),
    inset: (x: 3pt, y: 0pt),
    outset: (y: 3pt),
    radius: 2pt,
    content
  )
}

#let ubk(content) = {
  block(breakable: false, content)
}
/* syntax helpers */

#show: nbrg

#mtitle[
	Projet IA41 - Résolution de Tangram 
]
#fgl 

#scale(130%, reflow: true)[
	#grid(
		columns: (1fr, 1fr),
		inset: 2pt,
		[
			Luck Poyet 
			
			Élie Fabre
		],[
			#align(right)[
				
				Groupe n°
				
				Sujet n°$6$
			]
		]
		
	)
]
#pagebreak()

#scale(130%, reflow: true)[
	#outline(
		title: [Table des Matières],
		depth: 2,
		indent: auto
	)
]

#pagebreak() 

= Introduction
#mgl 

#h(1em) L'objectif de ce projet est de concevoir un algorithme de résolution de tangram, un jeu de société d'origine chinoise où le joueur doit agencer un set défini de tuiles de sorte à former le dessin proposé.

#h(1em) Dans cette optique, le programme doit permettre à l'utilisateur de soumettre un contour de forme cible avant de générer une formation de tuiles valide, remplissant sans chevauchement ni dépassement le patron.

= Formalisation & Analyse 
#mgl
#h(1em) Afin de répondre à la problématique, un *Algorithme d'Exploration d'Arbre pour CSP* est implémenté. 
Conceptuellement, ce dernier développe progressivement une solution en positionnant une à une les pièces du Tangram, en éliminant au plus tôt toute ébauche violant les contraintes posées.

== Analyse Géométrique 
#gl
#h(1em) Il est d'abord nécessaire de définir lesdites contraintes grâce auxquelles le programme pourra progresser dans la résolution du problème. 
Au premier abord, l'agencement des $7$ pièces dans le plan $(x, y, theta)$, où $theta$ représente l'orientation de la tuile, semble présenter une infinité de possibilités. 
Cependant, une analyse géométrique du jeu de Tangram ainsi que des choix architecturaux précoces dégagent plusieurs invariants forts permettant de discrétiser le problème.

=== Quantification de l'aire <sec:aire> 
#h(1em)En considérant l'aire du petit triangle comme unité de référence _ua_, peuvent être déterminées les aires respectives de chaque pièce.

#grid(
  columns: (1fr, 1fr),
  inset: 3pt,
  [
    #table(
      columns: 3,
      stroke: 0.1pt,
      inset: 5pt,
      [*Tuile*], [*Aire (_ua_)*], [*Quantité*],
      [Grand Triangle], [4], [2],
      [Moyen Triangle], [2], [1],
      [Carré], [2], [1],
      [Parallélogramme],[2], [1],
      [Petit Triangle], [1], [2],
      [*Figure Entière*], [*16*], [---]
    )
    
  ],[
    #wallquote[
     Cette quantification des aires fournit un premier filtre de validité instantané.\
      Qui plus est, au cours de l'exploration seront immédiatement écartées les branches présentant une aire résiduelle inférieure à celle des pièces restantes, tandis que le tri des tuiles par aire décroissante guidera l'ordre de placement.
    ]
  ]
)

=== Limitations Angulaires 
#h(1em) Les angles internes des pièces du Tangram sont limités aux valeurs $45°$, $90°$ et $135°$. Il en va de même pour la majorité des silhouettes, alors cantonnées à *8 orientations discrètes multiples de 45°*. 
Cependant, certaines d'entre elles présentent des orientations arbitraires, créant des cas particuliers (_e.g. la tête du fameux Tangram du coureur_).

#h(1em) Ces configurations angulairement hétérogènes ne font toutefois pas l'objet d'un traitement dédié et sont explicitement laissées hors du *Domaine de Compétence* retenu. 
Dès lors, le programme s'en tient à une approche stricte d'acceptation ou de rejet, n'admettant que les silhouettes alignées sur les orientations discrètes prises en charge et écartant d'emblée toute figure dérogeant à cette contrainte.

#wallquote[
   L'espace angulaire continu infini est ainsi ramené auxdites 8 orientations discrètes, réduisant drastiquement le nombre de branches à parcourir et permettant l'élagage immédiat de toute figure présentant un angle différent.
]

=== Spécificités Symétriques & Algorithmiques 
#h(1em) Certaines pièces présentent des caractéristiques géométriques distinctes, nécessitant des considérations supplémentaires ou au contraire permettant des optimisations de l'algorithme.

+ Le _parallélogramme_ est une forme chirale ne disposant d'aucun axe de symétrie. Son retournement axial engendre une *forme distincte* qu'aucune rotation plane ne peut atteindre. 
+ Le _carré_ demeure uniforme par pas de 90°, limitant ses orientations possibles à *2 plutôt que 8*.
+ Le set de tuiles contient plusieurs *doublons* strictement identiques: les petits & grands _triangles_.
#wallquote[
   La chiralité du _parallélogramme_ requiert un $2^("nd")$ état inversant ses sommets. 
  Parallèlement, les symétries rotationnelles & l'indiscernabilité des _triangles_ permettent, en cassant les symétries, un affinement significatif des branches à explorer.
]

== Représentation des Connaissances 
#gl
#h(1em) Une fois les contraintes définies se dresse le problème de la représentation de l'information, l'algorithme ne pouvant évaluer visuellement une figure. 
Afin de combiner efficacité algorithmique et facilité de représentation, une approche hybride est adoptée, combinant *représentation vectorielle* et *grille discrète triangulaire*.

=== Représentation Vectorielle 
#h(1em) Les silhouettes soumises par l'utilisateur ainsi que le rendu final de la solution sont encodés vectoriellement sous forme de listes ordonnées de sommets.
Ce format permet un affichage précis indépendant de la résolution ou de l'agrandissement. 
Cependant, la manipulation de tels polygones aux dimensions non entières lors de la recherche de solution s'avérerait à la fois mathématiquement coûteuse et sujette à des erreurs d'arrondi des nombres #qbg[float].

=== Discrétisation par Grille Triangulaire 

#h(1em) Ainsi, un maillage discret est conceptualisé pour le moteur de recherche PSC. 
Immédiatement un *verrou structurel fondamental* se profile. 
En effet, en reprenant comme référence le _petit triangle_, apparaît une séparation nette entre longueurs *entières* & longueurs *irrationnelles* (#qbg[Figure 1]).

#grid(
  columns: (1fr, 1.5fr),
  inset: 1pt,
  [
    #figure(
      box(width: 100pt, height: 115pt)[
        #place(top + left, dx: 15pt, dy: 5pt,
          polygon(
            fill: black,
            (0pt, 0pt),
            (0pt, 90pt),
            (90pt, 90pt),
          )
        )
        #place(top + left, dx: 3pt, dy: 50pt, text(fill: red)[1])
        #place(top + left, dx: 56pt, dy: 98pt, text(fill: red)[1])
        #place(top + left, dx: 65pt, dy: 38pt, text(fill: red)[$sqrt(2)$])
      ],
      caption: [
        Fracture entre côtés entiers & irrationnels pour toute pièce du jeu.
      ]
    )
  ],[
    #v(1em)
    #h(1em) Dès lors, sur une grille régulière, les unes s'alignent sur les axes verticaux / horizontaux et les autres sur les diagonales à 45°.
    Imposer une rotation de 45° à une tuile revient à projeter une grandeur irrationnelle sur un axe entier et inversement, empêchant toute discrétisation.
  ]
)

#wallquote[
  En conclusion, *aucune grille discrète régulière* n'est en capacité de représenter des pièces orientées à 0° & 45° simultanément. 
]

#h(1em) Pour pallier cette contrainte, nous réduisons explicitement notre *Domaine de Compétence* aux rotations de pièces à 90°, ce dernier conservant l'alignement des axes orthogonaux & diagonaux. 

#scale(90%, reflow:true)[_
  #h(1em) Cette décision fut motivée par la consultation de plusieurs implémentations ludiques du Tangram usant du même compromis.
  La priorité est ainsi donnée à la rapidité d'exécution & à l'efficience algorithmique au prix d'une couverture plus limitée.
_]

#h(1em) Finalement, toute contrainte considérée, l'algorithme encode la solution au sein d'une *grille triangulaire discrète*. 
Cette dernière est caractérisée par sa maille unitaire. Cette dernière est obtenue en subdivisant le _petit triangle_ en $4$ nouveaux triangles isocèles, formant un motif communément appelé un *pavage Tetrakis* (#qbg[Figure 2]). 

#grid(
  columns: (1fr, 1fr),
  inset: 2pt,
  [
    #v(1em)
    #h(1em) En reprenant l'unité d'aire _ua_ (cf. #qbg[@sec:aire]), une maille unitaire divise le _petit triangle_ en 4 pour une aire de $0.25$ _ua_. Cette configuration permet de diviser chaque figure valide en $64$ triangles élémentaires (16 _ua_ $times$ 4).
  ],[
    #figure(
      image("/assets/grid.png", width: 60%),
      caption: [La grille discrète implémentée, apposée \ sur le tracé initial des 7 tuiles.]
    )
    
  ]
)

#wallquote[
   Ce maillage discret permet l'encodage de toute figure sous forme de *matrice binaire*. 
  Les tests coûteux de géométrie vectorielle (chevauchement, collision, translation) sont ainsi réduits à de simples opérations logiques, en temps constant $O(1)$, permettant une démultiplication des solutions testées par seconde. 
]

=== Filtrage d'Entrée 

#h(1em) Le programme prend en entrée un contour vectoriel #qbg[.svg] qu'il convertit vers la grille discrète précédemment définie. 
Pour ce faire, la silhouette est normalisée à l'aire cible de 16 _ua_ et ses sommets sont projetés sur le maillage avec une faible tolérance numérique, dans l'optique d'absorber les éventuels arrondis & imprécisions.

#h(1em) Cette approche introduit le $2^"nd"$ compromis de notre *Domaine de Compétence*. 
Lors de la projection, la question d'un recalage souple replaçant toute arête hors-grille vers la maille la plus proche fut considérée.
Cependant, le déplacement arbitraire d'arêtes dans un motif aux éléments internes de sommets inconnus est structurellement problématique, brisant l'invariant d'aire de 16 _ua_ et rendant potentiellement insolvable la figure soumise.\
#h(1em) Dès lors, toute silhouette présentant un décalage géométrique avec la grille est *explicitement rejetée*.

#wallquote[
  L'implémentation d'un *filtrage initial strict* garantit l'intégrité mathématique de l'algorithme et prévient toute exploration de silhouette structurellement insolvable en l'état.
]

== Stratégie d'Exploration
#gl 

#h(1em) Bien que la transposition vers la grille permette une vérification géométrique instantanée (comparaison simple de masques de 64 bits), l'espace combinatoire reste bien trop vaste pour employer une exploration à l'aveugle. 
C'est pourquoi la résolution du problème est formalisée en tant que *Problème de Satisfaction de Contraintes*, résolu avec _backtracking_ et guidé par des _heuristiques d'élagage_ strictes.

=== Formalisation PSC 
#h(1em) Premièrement, le PSC est exprimé formellement par le *triplet $(X,D,C)$*.

- *Variables $X$*: Les 7 tuiles à positionner $X = \{T_(L 1), T_(L 2), T_M, S, P, T_(S 1), T_(S 2)\}$
 #grid(
   columns: (1fr,1fr),
   inset: 3pt,
   [
     #align(center)[
        #table(
          columns: 2,
          inset: 5pt,
          stroke: 0.2pt,
          [*Pièce*],[*Sigle*],
          [Triangle Large 1],[$T_(L 1)$],
          [Triangle Large 2],[$T_(L 2)$],
          [Triangle Moyen],[$T_M$],
        )
      ]
   ],[
      #table(
        columns: 2,
        inset: 5pt,
        stroke: 0.2pt,
          [Carré], [$S$],
        [Parallélogramme],[$P$],
        [Triangle Petit 1],[$T_(S 1)$],
        [Triangle Petit 2], [$T_(S 2)$]
      )
   ]
 )

- *Domaine $D$*: Pour chacune des 7 pièces, une position au sein de la silhouette est définie par un masque de 64 bits (cf #qbg[@sec:dom]). 
 Ainsi, le domaine de ces dernières correspond à l'ensemble des masques de bits valides (positions & rotations sur la grille) inclus dans la figure cible (pas de débordement). Ces domaines sont calculés une unique fois avant le démarrage même de la recherche.

- *Contraintes $C$*: Soient $X$ l'ensemble des pièces, $P_i$ l'ensemble des mailles couvertes par une pièce $i$ et $T$ la silhouette cible quadrillée.
  + *Inclusion*: $forall i in X, P_i subset.eq T$ $->$ Les coordonnées d'une pièce ne peuvent déborder de la silhouette cible. Cette contrainte est garantie par construction au sein des domaines.
  + *Non-Chevauchement*: Soient $i$ & $j$ deux pièces, l'intersection de $P_i "et" P_j$ est nécessairement vide. 
   C'est ici que le masque de bits prend tout son sens: l'exploration laborieuse de tous les sommets en présence est remplacée par un simple test conditionnel #qbg[```cpp mask(i) & mask(j) == 0```].
  + *Couverture Exacte*: L'union des $P_i$ est égale à $T$. Les 7 pièces totalisant les 64 triangles élémentaires et le chevauchement étant impossible, cette contrainte est mécaniquement satisfaite à l'instant où toutes les variables sont assignées.

=== Construction et Encodage des Domaines <sec:dom>
#h(1em) Plutôt que de manipuler des coordonnées géométriques $(x, y, theta)$ à chaque nœud de l'arbre, l'ensemble des placements légaux est *précalculé* avant la recherche sous forme d'entiers de 64 bits. 
Pour ce faire, chacun des 64 triangles élémentaires composant la silhouette valide $T$ reçoit un indice unique associé à un bit du masque. 
Quelle que soit l'envergure spatiale de la figure, la cible entière se résume ainsi à un masque constant dont tous les bits sont à 1.

#h(1em) Parallèlement, les 5 familles de tuiles sont modélisées par 17 *gabarits statiques* couvrant leurs orientations distinctes sur la grille : 4 par type de triangle, un seul pour le _carré_ du fait de son invariance à 90°, et 4 pour le _parallélogramme_ compte tenu de sa symétrie à 180° ainsi que de son retournement. 
Chaque gabarit est ensuite balayé sur l'ensemble des intersections de la boîte englobante de $T$. 
Dès lors que tous ses triangles élémentaires appartiennent à la silhouette, le placement correspondant est encodé en un *masque de 64 bits* puis ajouté au domaine initial de la pièce concernée.


=== Forward Checking

#h(1em) De manière à limiter l'exploration de branches caduques, un filtrage par anticipation est implémenté. 
À chaque nouveau placement, les domaines des pièces restantes sont mis à jour en retirant toute option $P_i$ entrant en collision avec l'ébauche actuelle.
Au cours du processus, si une pièce non placée voit son domaine totalement vidé, alors la branche est immédiatement élaguée.

=== Sélection par Cellule d'Ancrage & Heuristique MRV
#h(1em) Plutôt que de tester l'intégralité des placements libres d'une pièce sur le plateau, le programme adopte une exploration centrée sur les cellules restantes, suivant la philosophie de l'heuristique "*Minimum Remaining Values*". 
#scale(90%, reflow: true)[
  #h(1em) _De manière générale, l'heuristique MRV consiste à choisir en priorité la variable au domaine le plus réduit._
]

#h(1em) Ainsi, parmi les triangles élémentaires non couverts de $T$, l'algorithme sélectionne *$c^*$* couvert par le *plus petit nombre* de placements candidats encore en lice. 
Immédiatement, si aucun placement valide n'est capable de couvrir ladite cellule, un cul-de-sac est détecté et le programme effectue un backtracking.
Si des options existent, seules ces dernières sont explorées à ce nœud, l'algorithme explorant les pièces séquentiellement de l'aire la *plus grande à la plus petite*, dans l'optique de combler au plus vite l'espace résiduel.

#wallquote[
  En ciblant systématiquement l'emplacement le plus contraint $c^*$, le facteur de branchement est réduit à seulement quelques options par nœud tandis que les impasses sont détectées à une profondeur minimale.
]

=== Traitement des Symétries 

#h(1em) Les grands et petits triangles étant indiscernables, un algorithme naïf explorerait symétriquement les permutations ($T_(L 1), T_(L 2)$) & ($T_(L 2), T_(L 1)$) (idem pour $T_(S x)$).
L'exploration étant guidée de façon déterministe par $c^*$, imposer un *ordre chronologique de placement* ($T_(L 2)$ interdit tant que $T_(L 1)$ n'est pas posé, idem pour $T_(S 2)$ et $T_(S 1)$) suffit à briser cette symétrie sans nuire à la complétude — contrairement à une contrainte sur les indices ($"id"(T_(L 1)) < "id"(T_(L 2))$), incompatible avec le choix spatial de $c^*$.

#wallquote[
  Immédiatement, casser les symétries permet une division de facteur 4 de l'espace de recherche redondant.
]

=== Élagage Topologique <sec:elto>
#h(1em) Lors du placement d'une pièce, l'espace de recherche peut se fragmenter en plusieurs îlots d'aire $k$ (en reprenant le triangle élémentaire de 0.25 _ua_: $k = n_"triangles"$).
L'*invariant d'aire* (cf #qbg[@sec:aire]) permet alors de dégager 3 nouveaux critères d'élagage:

+ *Divisibilité (modulo 4):* Chaque pièce du Tangram occupe une aire égale à un multiple entier de 1 _ua_, soit 4 _triangles élémentaires_. Dès lors, tout îlot restant avec $k mod 4 != 0$ est impossible à combler.

+ *Taille Minimale:* Pour les mêmes raisons, tout îlot présentant $k < 4$ condamne la branche actuelle.

+ *Parité d'Aire:* Une fois les _petits triangles_ $T_(S x)$ placés, toutes les pièces restantes présentent des aires paires de 2 _ua_ ou 4 _ua_ (respectivement 8 & 16 _triangles élémentaires_).
 Vérifier $k mod 8 !=0$ détecte alors les branches caduques. 




= Méthode Implémentée 
#mgl 

#h(1em) Une fois le modèle théorique défini, ce dernier doit être traduit en une architecture logicielle python. 
Cette section décrit la définition de cette dernière, en détaillant étape par étape les différentes structures de données permettant la transition entre géométrie vectorielle et logique binaire, suivies du déroulement théorique de l'algorithme PSC.

== Architecture du Pipeline <sec:archpipe>
#gl 

#h(1em) Analyse géométrique et exploration combinatoire sont découplés à travers *4 modules sequentiels*:

+ *Ingestion & Normalisation:*
  Premièrement, le contour vectoriel #qbg[.svg] soumi est lu, centré et normalisé pour ramener la surface à 16 _ua_.

+ *Filtrage & Discrétisation:* 
  Ledit contour est projeté sur le pavage discret, testé à 0° & 45° pour accepter les figures intégralement inclinées. 
  Tout polygone ne comptant pas $64$ tuiles est immédiatement rejeté. Dans le cas contraire les tables spatiales sont construites, assignant un bit par triangle élémentaire.

+ *Génération des Domaines:*
  Vient ensuite le pré-calcul des domaines. Les 17 gabarits canoniques sont balayés sur la grille, les options valides sont enregistrées (cf #qbg[@sec:dom]).

+ *Résolution PSC & Output:* 
  Le programme exécute le backtracking jusqu'à trouver l'éventuelle solution finale. Les 7 placements retenus subissent une *projection inverse* vers l'output vectoriel.

== Structure de Données & Variables d'État
#gl
#h(1em) Lors de la discrètisation en un entier 64-bit (cf #qbg[@sec:archpipe]), toute la connaissance spatiale en 2D de la figure est perdue.
C'est pourquoi cette dernière est avant cela encodée à travers *3 structures de données*.

#h(1em) La table bijective #qbg[`cell_to_bit`] associe chaque triangle élémentaire aux coordonées $(x,y,"quadrant")$ à son indice de bit $0..63$.
Parmi les tuiles de la figure, le tableau #qbg[`adj[64]`]recense les relations d'adjacence entre ces dernières, permettant l'exploration _`flood-fill`_ lors de l'*élagage topologique* (cf #qbg[@sec:elto]).
Enfin, une table de métadonnées associe chaque identifiant de tuile `(pièce, p_id)` à sa représentation polygonale exacte $(x,y,theta,"Flip")$. 

#h(1em) Ce découplage permet ainsi d'encoder chaque noeud de l'_arbre de recherche_ en seulement *4 variables légères*: 

#table(
    columns: 3,
    stroke: 0.1pt,
    inset: 5pt,
    [*Variable d'état*], [*Type*], [*Rôle dans la recherche*],
    [#qbg[board_mask]], [Entier $64$ bits], [Union des pièces déjà posées, chaque bit indiquant le recouvrement d'un triangle unitaire.],
    [#qbg[remaining]], [Liste _(7 à 0 él.)_], [Pièces non encore assignées parmi $X$. Cette variable est intrinséquement encodée dans ```py domains.keys()```.],
    [#qbg[domains]], [Dict. de Listes], [Les _bitmasks_ propres à chaque pièce restant sans collision avec `board_mask`.],
    [#qbg[stack]], [Liste de tuples], [Historique des couples `(piece, p_id)` menant à la solution.]
)

#wallquote[
  Dès lors, la transition d'un noeud parent vers un enfant ne nécessite que de simples operations `OR` binaire et filtrages d'entiers.
]

#pagebreak(weak: true)
== Résolution PSC
#gl

#h(1em) Comme mentionné précédemment, l'algorithme opère par une exploration *Depth First Search* (_DFS_) avec *Backtracking*.
À chaque nœud de l'arbre, l'appel récursif `Resoudre_Tangram(board_mask, remaining, domains, stack)` enchaîne séquentiellement l'_Heuristique MRV_, le _Cassage des Symétries_, l'_Élagage Topologique_ et le _Forward Checking_ (#qbg[@fig:psc-flow]).

#{
  let c-ink = luma(45)
  let c-muted = luma(110)
  let c-border = luma(150)
  let c-bg = luma(248)
  let c-ok-bg = rgb("#edf7ef")
  let c-ok-fg = rgb("#246338")
  let c-err-bg = rgb("#fdf0f0")
  let c-err-fg = rgb("#992b2b")
  let c-skip-bg = luma(240)
  let c-skip-fg = luma(75)
  let cols = (61%, 15%, 24%)

  let badge(n) = box(
    width: 13pt,
    height: 13pt,
    radius: 7pt,
    fill: c-ink,
    baseline: 20%,
    align(center + horizon, text(size: 7.5pt, weight: "bold", fill: white)[#n]),
  )

  let step-box(num, title, desc, fill: white, stroke: 0.65pt + c-border) = block(
    width: 100%,
    fill: fill,
    stroke: stroke,
    radius: 3pt,
    inset: (x: 7pt, y: 5.5pt),
    spacing: 0pt,
    breakable: false,
  )[
    #grid(
      columns: (auto, 1fr),
      column-gutter: 6pt,
      align: (left + horizon, left + horizon),
      badge(num),
      [
        #text(size: 8.5pt, weight: "bold", fill: c-ink)[#title]
        #if desc != none {
          linebreak()
          text(size: 7.6pt, fill: luma(65))[#desc]
        }
      ],
    )
  ]

  let outcome-pill(body, bg: c-skip-bg, fg: c-skip-fg) = block(
    width: 100%,
    fill: bg,
    stroke: 0.6pt + fg.lighten(35%),
    radius: 3pt,
    inset: (x: 5pt, y: 4.5pt),
    spacing: 0pt,
    breakable: false,
    align(center + horizon, text(size: 7.6pt, weight: "semibold", fill: fg)[#body]),
  )

  let varrow(lbl: none, h: 16pt) = box(width: 100%, height: h)[
    #place(top + center, line(start: (0pt, 0pt), end: (0pt, h - 4.5pt), stroke: 0.75pt + c-muted))
    #place(top + center, dy: h - 4.5pt, polygon(fill: c-muted, (-2.6pt, 0pt), (2.6pt, 0pt), (0pt, 4.5pt)))
    #if lbl != none {
      place(horizon + center, dx: 24pt, dy: -1pt, text(size: 7pt, style: "italic", fill: c-muted)[#lbl])
    }
  ]

  let harrow(lbl, col: c-muted) = box(width: 100%, height: 18pt)[
    #place(top + center, dy: -1pt, text(size: 7pt, style: "italic", fill: col)[#lbl])
    #place(horizon + left, dy: 2pt, line(length: 100% - 4pt, stroke: 0.75pt + col))
    #place(horizon + right, dy: 2pt, polygon(fill: col, (0pt, -2.5pt), (4.5pt, 0pt), (0pt, 2.5pt)))
  ]

  let flow-row(left-cell, arrow-cell, right-cell, padded: true) = pad(x: if padded { 7pt } else { 0pt })[
    #grid(
      columns: cols,
      align: (center + horizon, center + horizon, center + horizon),
      left-cell, arrow-cell, right-cell,
    )
  ]

  let arrow-row(lbl: none, h: 16pt, padded: true) = pad(x: if padded { 7pt } else { 0pt })[
    #grid(
      columns: cols,
      align: center,
      varrow(lbl: lbl, h: h), [], [],
    )
  ]

  [
    #v(0.3em)
    #figure(
      kind: image,
      block(width: 100%, breakable: false, inset: (y: 2pt))[
        #set block(spacing: 0pt)
        #stack(
          dir: ttb,
          spacing: 0pt,
          // Entry state pill
          flow-row(
            block(
              width: 100%,
              fill: c-ink,
              radius: 3pt,
              inset: (x: 8pt, y: 5pt),
              spacing: 0pt,
              align(center, text(size: 7.8pt, fill: white)[
                *État d'entrée* : #raw("board_mask"), #raw("remaining"), #raw("domains"), #raw("stack")
              ]),
            ),
            [],
            [],
          ),
          arrow-row(),

          // Step 1
          flow-row(
            step-box(1, [Condition d'arrêt], [`board_mask == (1 << 64) - 1` ?]),
            harrow([Oui], col: c-ok-fg),
            outcome-pill([*Succès* : Retour `stack`], bg: c-ok-bg, fg: c-ok-fg),
          ),
          arrow-row(lbl: [Non]),

          // Step 2
          flow-row(
            step-box(2, [Sélection MRV], [Cellule libre $c^*$ couverte par le moins de candidats actifs]),
            harrow([0 cand.], col: c-err-fg),
            outcome-pill([*Échec* : Backtrack], bg: c-err-bg, fg: c-err-fg),
          ),
          arrow-row(),

          // Step 3
          flow-row(
            step-box(3, [Tri _Largest-First_], [Candidats `(piece, p_id, mask)` couvrant $c^*$ par aire décroissante]),
            [],
            [],
          ),
          arrow-row(h: 18pt),

          // Candidate Loop Container
          block(
            width: 100%,
            fill: c-bg,
            stroke: (paint: c-border, thickness: 0.75pt, dash: "dashed"),
            radius: 4pt,
            inset: (x: 7pt, top: 7pt, bottom: 8pt),
            spacing: 0pt,
          )[
            #stack(
              dir: ttb,
              spacing: 0pt,
              align(left)[
                #box(
                  fill: luma(228),
                  radius: 2pt,
                  inset: (x: 6pt, y: 2.5pt),
                  text(size: 7.5pt, weight: "bold", fill: c-ink)[
                    Boucle : pour chaque candidat `(piece, p_id, mask)`
                  ],
                )
              ],
              v(6pt),

              // Step 4
              flow-row(
                padded: false,
                step-box(4, [Filtre de Symétrie & Mise à jour], [$T_(L 1)$ avant $T_(L 2)$, $T_(S 1)$ avant $T_(S 2)$ #h(3pt)·#h(3pt) `new_board = board_mask | mask`]),
                harrow([Violé], col: c-skip-fg),
                outcome-pill([↺ Candidat suivant]),
              ),
              arrow-row(padded: false),

              // Step 5
              flow-row(
                padded: false,
                step-box(5, [Élagage Topologique], [_Flood-Fill_ sur `~new_board` : test $k mod 4$ et parité $k mod 8$]),
                harrow([Îlot inv.], col: c-skip-fg),
                outcome-pill([↺ Candidat suivant]),
              ),
              arrow-row(padded: false),

              // Step 6
              flow-row(
                padded: false,
                step-box(6, [Forward Checking], [Filtrage des collisions (`m & mask == 0`) sur `next_domains`]),
                harrow([Dom. vide], col: c-skip-fg),
                outcome-pill([↺ Candidat suivant]),
              ),
              arrow-row(padded: false),

              // Recursive descent
              flow-row(
                padded: false,
                step-box(
                  [↪],
                  [Descente Récursive],
                  text(size: 7.1pt)[`Resoudre_Tangram(new_board, next_remaining, next_domains, stack')`],
                  fill: luma(240),
                  stroke: 0.9pt + c-ink,
                ),
                stack(
                  dir: ttb,
                  spacing: 3pt,
                  harrow([Succès], col: c-ok-fg),
                  harrow([Échec], col: c-skip-fg),
                ),
                stack(
                  dir: ttb,
                  spacing: 3pt,
                  outcome-pill([*Retour* `res`], bg: c-ok-bg, fg: c-ok-fg),
                  outcome-pill([↺ Candidat suivant]),
                ),
              ),
            )
          ],

          arrow-row(lbl: [Épuisé], h: 18pt),

          // Post-loop Backtrack
          flow-row(
            outcome-pill([*Tous les candidats échouent* : Retour Échec (Backtrack)], bg: c-err-bg, fg: c-err-fg),
            [],
            [],
          ),
        )
      ],
      caption: [Organigramme d'exécution d'un nœud de l'exploration DFS avec filtres d'élagage successifs.],
    ) <fig:psc-flow>

  ]
}
= Cas d'Utilisation 
#mgl 

= Résultats Obtenus 
#mgl 

= Conclusion
#mgl 


