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

#h(1em) L'objectif de ce projet est de concevoir un algorithme de résolution de tangram, un jeu de société d'origine Chinoise où le joueur doit agencer un set défini de tuiles de sorte à former le dessin proposé.

#h(1em) Dans cette optique, le programme doit permettre à l'utilisateur de soumettre un contour de forme cible avant de générer une formation de tuile valide, remplissant sans chevauchement ni dépassement le patron.

= Formalisation & Analyse 
#mgl
#h(1em) Afin de répondre à la problématique, un *Algorithme d'Exploration d'Arbre pour CSP* est implémenté. 
Conceptuellement, ce dernier développe progressivement une solution en positionnant une à une les pièces du Tangram, en éliminant au plus tôt toute ébauche violant les contraintes posées.

== Analyse Géométrique 
#gl
#h(1em) Il est d'abord nécessaire de définir lesdites contraintes grâce auxquelles le programme pourra progresser dans la résolution du problème. 
Au premier abord, l'agencement des $7$ pièces dans le plan $(x, y, theta)$, où $theta$ représente l'orientation de la tuile, semble présenter une infinité de possibilité. 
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
      [Parallèlogramme],[2], [1],
      [Petit Triangle], [1], [2],
      [*Figure Entière*], [*16*], [---]
    )
    
  ],[
    #wallquote[
     Cette quantification des aires fournit un premier filtre de validité instantané.\
      Qui plus est, au cours de l'exploration seront immédiatement écartées les branches présentant une aire résiduelle inférieure à celle des pièces restantes, tandis que le tri des tuiles par aires décroissantes guidera l'ordre de placement.
    ]
  ]
)

=== Limitations Angulaires 
#h(1em) Les angles internes des pièces du Tangram sont limités aux valeurs $45°$, $90°$ et $135°$. Il en va de même pour la majorité des silhouettes, alors cantonnées à *8 orientations discrètes multiples de 45°*. Cependant, certaines d'entre elles présentent des orientations arbitraires, créant des cas particuliers que le programme doit addresser. 
(_e.g. la tête du fameux Tangram du coureur_) 

#h(1em)De par la nature des pièces, de telles configurations impliquent un unique point de contact entre 2 sections angulairement hétérogènes. 
Ainsi, en découpant la figure soumise par ces éventuels points de contact, l'algorithme peut alors détecter l'angle dominant d'un sous-élement et normaliser ce dernier dans le plan usuel 0° | 45° | 90°. 
Sont ensuite réparties les 7 pièces sur les différents plans, avant de rétablir les orientations initiales lors de l'affichage.

#wallquote[
   Une fois les sous-éléments définis, l'espace angulaire continu infini est ramené auxdites 8 orientations discrètes, réduisant drastiquement le nombre de branches à parcourir ainsi que permettant l'élagage immédiat de toute figure présentant un angle différent.
]

=== Spécificités Symétriques & Algorithmiques 
#h(1em) Certaines pièces présentent des caractéristiques géométriques distinctes, nécessitant des considérations supplémentaires ou au contraire permettant des optimisations de l'algorithme.

+ le _parallèlogramme_ est une forme chirale ne disposant d'aucun axe de symétrie. Son retournement axial engendre une *forme distincte* qu'aucune rotation plane ne peut atteindre. 
+ Le _carré_ demeure uniforme par pas de 90°, limitant ses orientations possibles à *2 plutôt que 8*.
+ Le set de tuiles contient plusieurs *doublons* strictement identiques: les petits & grands _triangles_.
#wallquote[
   La chiralité du _parallèlogramme_ requiert un $2^("nd")$ état inversant ses sommets. 
  Parallèlement, les symétries rotationnelles & indiscernabilité des _triangles_ permettent, en cassant les symétries, un affinement significatif des branches à explorer.
]

== Représentation des Connaissances 
#gl
#h(1em) Une fois les contraintes définies se dresse le problème de la représentation de l'information, l'algorithme ne pouvant évaluer visuellement une figure. 
Afin de combiner efficacité algorithmique et facilité de représentation, une approche hybride est adoptée, combinant *représentation vectorielle* et *grille discrète triangulaire*.

=== Représentation Vectorielle 
#h(1em) Les silhouettes soumises par l'utilisateur ainsi que le rendu final de la solution sont encodés vectoriellement sous forme de listes ordonnées de sommets.
Ce format permet un affichage précis indépendant de la résolution ou agrandissement. 
Cependant, la manipulation de tels polygones aux dimensions non-entières lors de la recherche de solution s'avèrerait à la fois mathématiquement coûteuse et sujet à des erreurs d'arrondissement des nombres #qbg[float].

=== Discrétisation par Grille Triangulaire 

#h(1em) Ainsi, un maillage discret est conceptualisé pour le moteur de recherche PSC. 
Immédiatement un *verrou structurel fondamental* se profile. 
En effet, en reprenant comme référence le _petit triangle_, apparait une séparation nette entre longueurs *entières* & longueurs *irrationnelles* (#qbg[Figure 1]).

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
    #h(1em) Dès lors sur une grille régulière, les unes s'alignent sur les axes verticaux / horizontaux et les autres sur les diagonales à 45°.
    Imposer une rotation de 45° à une tuile revient à projeter une grandeur irrationnelle sur un axe entier et inversement, empêchant toute discrétisation.
  ]
)

#wallquote[
  En conclusion, *aucune grille discrète régulière* n'est en capacité de représenter des pièces orientées à 0° & 45° simultanément. 
]

#h(1em) Pour palier à cette contrainte, nous réduisons explicitement notre *Domaine de Compétence* aux rotations de pièce à 90°, ce dernier conservant l'alignement des axes orthogonaux & diagonaux. 

#scale(90%, reflow:true)[_
  #h(1em) Cette décision fut motivée par la consultation de plusieurs implémentations ludiques du Tangram usant du même compromis.
  La priorité est ainsi donné à la rapidité d'exécution & l'efficience algorithmique au prix d'une couverture plus limitée.
_]

#h(1em) Finalement, toute contrainte considérée, l'algorithme encode la solution au sein d'une *grille triangulaire discrète*. 
Cette dernière est caractérisée par sa maille unitaire. Cette dernière est obtenue en subdivisant le _petit triangle_ en $4$ nouveaux triangles isocèles, formant un motif communément appelé un *pavage Tetrakis* (#qbg[Figure 2]). 

#grid(
  columns: (1fr, 1fr),
  inset: 2pt,
  [
    #v(1em)
    #h(1em) En reprenant l'unité d'aire _ua_ (cf @sec:aire), une maille unitaire divise le _petit triangle_ en 4 pour une aire de $0.25$ _ua_. Cette configuration permet de diviser chaque figure valide en $64$ triangles élémentaire (16 _ua_ $times$ 4).
  ],[
    #figure(
      image("/assets/grid.png", width: 60%),
      caption: [La grille discrète implémentée, apposée \ sur le tracé initial des 7 tuiles.]
    )
    
  ]
)

#wallquote[
   Ce maillage discret permet l'encodage de toute figure sous forme de *matrice binaire*. 
  Les tests coûteux de géométrie vectorielle (chevauchement, collision, translation) sont ainsi réduits à de simples opérations logiques, de temps constant $O(1)$, permettant une démultiplication des solutions testées par seconde. 
]

=== Filtrage d'Entrée 

#h(1em) Le programme prend en entrée un contour vectoriel #qbg[.svg] qu'il convertit vers la grille discrète précedemment définie. 
Pour ce faire, la silhouette est normalisée à l'aire cible de 16 _ua_ et ses sommets projetés sur le maillage avec une faible tolérance numérique, dans l'optique d'absorber les éventuels arrondis & imprécisions.

#h(1em) Cette approche introduit le $2^"nd"$ compromis de notre *Domaine de Compétence*. 
Lors de la projection, la question d'un recalage souple replaçant toute arrête hors-grille vers la maille la plus proche fut considérée.
Cependant, le déplacement arbitraire d'arrête dans un motif aux éléments internes de sommets inconnus est structurellement problématique, brisant l'invariant d'aire de 16 _ua_ et rendant potentiellement insolvable la figure soumise.\
#h(1em) Dès lors, toute silhouette présentant un décalage géométrique avec la grille est *explicitement rejetée*.

#wallquote[
  L'implémentation d'un *filtrage initial strict* garantit l'intégrité mathématique de l'algorithme et prévient toute exploration de silhouette structurellement insolvable en l'état.
]

== Stratégie d'Exploration
#gl 

#h(1em) Bien que la transposition vers grille permet une vérification géométrique instantanée (comparaison simple de masques de 64 bits), l'espace combinatoire reste bien trop vaste pour employer une exploration à l'aveugle. 
C'est pourquoi la résolution du problème est formalisée en tant que *Problème de Satisfaction de Contrainte*, résolu avec _backtracking_ et guidé par des _heuristiques d'élagage_ strictes.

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
        [Triange Petit 1],[$T_(S 1)$],
        [Triangle Petit 2], [$T_(S 2)$]
      )
   ]
 )

- *Domaine $D$*: pour chaque pièce, 

- *Contraintes $C$*:

= Méthode Implémentée 
#mgl 

= Cas d'Utilisation 
#mgl 

= Résultats Obtenus 
#mgl 

= Conclusion
#mgl 
