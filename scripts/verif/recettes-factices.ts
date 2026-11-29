// Des recettes fixes pour la vérification gratuite : elles passent les vrais contrôles du serveur (MCP et catalogue).

type Ligne = { nom: string; qte: number; unite: string }
export const l = (nom: string, qte: number, unite = "g"): Ligne => ({ nom, qte, unite })
export const recette = (nom: string, description: string, cuisine: string, ingredients: Ligne[]) => ({
  nom,
  description,
  cuisine,
  portions: 4,
  ingredients: [...ingredients, l("sel", 5)],
  etapes: [
    // une dose qui suit les portions (fiche recette) et une durée qui donne un minuteur (cuisine) : les flows Maestro les lisent
    { texte: `Préparer les ingrédients de : ${nom} (${ingredients.map((i) => i.nom).join(", ")}). Saler avec 5 g de sel`, min: 15 },
    { texte: `Cuire : ${nom}, à feu moyen, 20 min, jusqu'à ce que ce soit tendre`, min: 30 },
  ],
  frigo_jours: 4,
  congelable: true,
  froid: false,
  jour_j: "Réchauffer 3 min au micro-ondes à pleine puissance",
  rangement: "Boîtes hermétiques d'une portion",
})

// sans allergène du catalogue : un foyer allergique (arachides ou autre) les mange toutes
export const IDEES = [
  recette("Dinde au riz et aux carottes", "Carottes fondantes et riz basmati", "française", [l("filet de dinde", 520), l("riz basmati", 320), l("carotte", 600), l("huile d'olive", 30, "ml")]),
  recette("Dahl de lentilles corail", "Au lait de coco et aux épinards", "indienne", [l("lentilles corail", 300), l("lait de coco", 400, "ml"), l("oignon jaune", 150), l("épinards frais", 400), l("tomate", 300), l("curcuma", 3)]),
  recette("Poulet aux poivrons et riz thaï", "Poivrons rouges sautés", "thaïlandaise", [l("blanc de poulet", 500), l("poivron rouge", 600), l("riz thaï", 300), l("huile neutre", 20, "ml")]),
  recette("Chili de bœuf aux haricots rouges", "Mijoté au cumin", "mexicaine", [l("bœuf haché 5 %", 450), l("haricots rouges en conserve", 2, "piece"), l("tomate", 600), l("cumin", 4)]),
  recette("Ratatouille et quinoa", "Légumes d'été mijotés à l'huile d'olive", "française", [l("courgette", 400), l("aubergine", 300), l("tomate", 300), l("quinoa", 240), l("huile d'olive", 30, "ml")]),
  recette("Tajine de poulet aux pois chiches", "Carottes et oignons confits", "marocaine", [l("cuisse de poulet", 600), l("pois chiches en conserve", 1, "piece"), l("carotte", 300), l("oignon jaune", 150)]),
  recette("Patate douce et lentilles vertes", "Épinards frais et huile d'olive", "levantine", [l("patate douce", 600), l("lentilles vertes", 250), l("épinards frais", 200), l("huile d'olive", 20, "ml")]),
]
