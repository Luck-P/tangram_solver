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
  v(1em)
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
			Luck Poyet \
			Elie Fabre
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
#v(3em) 
#pagebreak() 

= 1. Introduction
#mgl 

#h(1em) L'objectif de ce projet est de concevoir un algorithme de résolution de tangram, un jeu de société d'origine Chinoise où le joueur doit agencer un set défini de tuiles de sorte à former le dessin proposé.

#h(1em) Dans cette optique, le programme doit permettre à l'utilisateur de soumettre un contour de forme cible avant de générer une formation de tuile valide, remplissant sans chevauchement ni dépassement le patron.

= 2. Formalisation & Analyse 
#mgl
#h(1em) Afin de répondre à la problématique, un *Algorithme d'Exploration d'Arbre pour CSP* est implémenté. 
Conceptuellement, ce dernier développe progressivement une solution en positionnant une à une les pièces du Tangram, en éliminant au plus tôt toute ébauche violant les contraintes.

== 2.1 Analyse Géométrique 
#gl
#h(1em) Il est d'abord nécessaire de définir lesdites contraintes grâce auxquelles le programme pourra progresser dans la résolution du problème. 
Au premier abord, l'agencement des $7$ pièces dans le plan $(x, y, theta)$, où $theta$ représente l'orientation de la tuile, semble présenter une infinité de possibilité. 
Cependant, une analyse géométrique du jeu de Tangram ainsi que des choix architecturaux précoces dégagent plusieurs invariants forts permettant de discrétiser le problème.

=== Quantification de l'aire --- 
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
      #h(1em) Cette quantification des aires fournit un premier filtre de validité instantané. \
      Qui plus est, au cours de l'exploration seront immédiatement écartées les branches présentant une aire résiduelle inférieure à celle des pièces restantes. \
      Enfin, le tri des tuiles par aires décroissantes guidera l'ordre de placement.
    ]
  ]
)

=== Limitations Angulaires ---
#h(1em) Les angles internes des pièces du Tangram sont limités aux valeurs $45°$, $90°$ et $135°$. Il en va de même pour la majorité des silhouettes, alors cantonnées à *8 orientations discrètes multiples de 45°*. Cependant, certaines d'entre elles présentent des orientations arbitraires, créant des cas particuliers que le programme doit addresser.

#h(1em)De par la nature des pièces, de telles configurations impliquent un unique point de contact entre 2 sections angulairement hétérogènes. 
Ainsi, en découpant la figure soumise par ces éventuels points de contact, l'algorithme peut alors détecter l'angle dominant d'un sous-élement et normaliser ce dernier dans le plan usuel 0° | 45° | 90°. 
Sont ensuite réparties les 7 pièces sur les différents plans, avant de rétablir les orientations initiales lors de l'affichage.

#wallquote[
  #h(1em) Une fois les sous-éléments définis, l'espace angulaire continu infini est ramené auxdites 8 orientations discrètes, réduisant drastiquement le nombre de branches de l'abre des possibles ainsi que permettant 
]

=== Spécificités Symétriques & Algorithmiques ---
#h(1em) Certaines pièces présentent des caractéristiques géométriques distinctes, nécessitant des considérations supplémentaires ou au contraire permettant des optimisations de l'algorithme.

+ le _parallèlogramme_ est une forme chirale ne disposant d'aucun axe de symétrie. Son retournement axial engendre une *forme distincte* qu'aucune rotation plane ne peut atteindre. 
+ Le _carré_ demeure uniforme par pas de 90°, limitant ses orientations possibles à *2 plutôt que 8*.
+ Le _set de tuiles_ contient plusieurs *doublons* strictement identiques: les petits & grands _triangles_.
#wallquote[
  #h(1em) La chiralité du _parallèlogramme_ requiert un $2^("nd")$ état inversant ses sommets. 
  Parallèlement, les symétries rotationnelles & indiscernabilité des _triangles_ permettent, en cassant les symétries, un affinement significatif des branches à explorer.
]
#ubk[
== 2.2 Représentation des Connaissances 
#gl
#h(1em) Une fois les contraintes définies se dresse le problème de la représentation de l'information, l'algorithme ne pouvant évaluer visuellement une figure.

== 2.3 Stratégie d'Élagage 
#gl 

= 3. Méthode Implémentée 
#mgl 

= 4. Cas d'Utilisation 
#mgl 

= 5. Résultats Obtenus 
#mgl 

= 6. Conclusion
#mgl 
