// Le catalogue figé du banc : 48 recettes pour 4 portions. Changer une ligne change les mesures de reference.tsv.
import type { Recette } from "../schemas.ts"

export type RecetteBanc = Recette & { equipement: "four"[] }
type Options = { frigo?: number; congelable?: boolean; froid?: boolean; four?: boolean; min?: number }

const DEFAUT = { frigo: 3, congelable: true, froid: false, four: false, min: 35 }

// « nom:qte » en g, sauf « nom:qte:unite »
function r(nom: string, cuisine: string, lignes: string[], options: Options = {}): RecetteBanc {
  const o = { ...DEFAUT, ...options }
  const ingredients = lignes.map((l) => {
    const [article, qte, unite = "g"] = l.split(":")
    return { nom: article, qte: Number(qte), unite: unite as "g" }
  })
  return {
    nom,
    description: "",
    cuisine,
    portions: 4,
    ingredients,
    etapes: [{ texte: `Préparer et cuire : ${ingredients.map((l) => l.nom).join(", ")}.`, min: o.min }],
    frigo_jours: o.frigo,
    congelable: o.congelable,
    froid: o.froid,
    jour_j: "",
    rangement: "",
    equipement: o.four ? ["four"] : [],
  }
}

const huile = "huile d'olive:30:ml"
const froid = { froid: true, congelable: false }
// le poisson est déclaré 3 jours : la limite de 2 jours doit venir de l'application
const poisson = { congelable: false }

export const RECETTES: RecetteBanc[] = [
  // vegan
  r("Dahl de lentilles corail", "indienne", ["lentilles corail:280", "riz basmati:320", "épinards frais:400", "carotte:400", "lait de coco:400:ml"]),
  r("Chili de haricots rouges", "mexicaine", ["haricots rouges en conserve:3:piece", "riz blanc:320", "poivron rouge:400", "tomates concassées en conserve:2:piece", huile]),
  r("Couscous aux pois chiches", "marocaine", ["pois chiches en conserve:3:piece", "semoule de couscous:320", "courgette:400", "carotte:400", huile]),
  r("Curry de tofu", "thaïlandaise", ["tofu ferme:600", "riz thaï:320", "brocoli:800", "lait de coco:400:ml", "pâte de curry:40"]),
  r("Sauté de tofu au soja", "japonaise", ["tofu fumé:600", "nouilles de riz:320", "chou vert:500", "carotte:300", "sauce soja:60:ml"]),
  r("Salade de lentilles", "française", ["lentilles vertes:280", "pomme de terre à chair ferme:1000", "tomate:500", "concombre:1:piece", huile], froid),
  r("Taboulé de quinoa", "levantine", ["pois chiches en conserve:3:piece", "quinoa:320", "concombre:1:piece", "tomate:500", "menthe:20", huile], froid),
  r("Mijoté de haricots blancs", "italienne", ["haricots blancs en conserve:3:piece", "polenta:320", "courgette:400", "tomates concassées en conserve:2:piece", huile]),
  r("Buddha bowl au tahini", "libanaise", ["pois chiches en conserve:3:piece", "boulgour:320", "aubergine:800", "tahini:60", "citron:1:piece"], { four: true }),
  r("Lentilles brunes au cumin", "turque", ["lentilles brunes:280", "riz complet:320", "carotte:500", "oignon jaune:300", "cumin:5", huile]),
  r("Wok de tempeh", "vietnamienne", ["tempeh:600", "riz blanc:320", "haricot vert:500", "poivron rouge:300", "huile de sésame:20:ml"]),
  r("Patates douces aux haricots", "mexicaine", ["haricots rouges en conserve:3:piece", "patate douce:1000", "poivron jaune:400", "tomate:400", huile], { four: true }),
  r("Soupe de pois cassés", "française", ["pois cassés:280", "pomme de terre à chair tendre:1000", "poireau:500", "carotte:300", huile]),
  r("Pâtes aux pois chiches", "italienne", ["pois chiches en conserve:3:piece", "pâtes courtes:320", "tomates pelées en conserve:2:piece", "courgette:400", huile]),
  r("Cacahuètes et tofu façon satay", "indonésienne", ["tofu ferme:600", "riz basmati:320", "chou-fleur:800", "beurre de cacahuète:60", "cacahuète:40"]),
  r("Ragoût géorgien de haricots", "géorgienne", ["haricots rouges en conserve:3:piece", "sarrasin:320", "aubergine:500", "tomate:300", "noix:40"]),
  r("Curry de pois chiches", "indienne", ["pois chiches en conserve:3:piece", "riz rond:320", "épinards surgelés:800", "lait de coco:200:ml", "curcuma:5"]),
  r("Lentilles blondes à la marocaine", "marocaine", ["lentilles blondes:280", "pomme de terre à chair ferme:1000", "courge butternut:800", "ras el hanout:8", huile]),
  r("Poêlée de tofu aux champignons", "coréenne", ["tofu ferme:600", "riz blanc:320", "champignon de Paris:500", "pak choï:300", "gochujang:30"]),
  r("Flageolets et légumes rôtis", "espagnole", ["flageolets en conserve:3:piece", "pomme de terre à chair ferme:1000", "poivron vert:400", "courgette:400", "coriandre fraîche:20", huile], { four: true }),
  // végétarien
  r("Omelette aux légumes", "espagnole", ["œuf:8:piece", "pomme de terre à chair ferme:1000", "courgette:500", "oignon jaune:300", huile], { congelable: false }),
  r("Gratin de courge au comté", "française", ["comté:400", "pomme de terre à chair tendre:1000", "courge butternut:800", "crème liquide:200:ml"], { four: true }),
  r("Pâtes au pesto et mozzarella", "italienne", ["mozzarella:400", "pâtes longues:320", "tomate cerise:500", "courgette:300", "pesto:80"]),
  r("Salade grecque au quinoa", "grecque", ["feta AOP:400", "quinoa:320", "concombre:2:piece", "tomate:400", "olive noire:40", huile], froid),
  r("Riz sauté aux œufs", "chinoise", ["œuf:8:piece", "riz blanc:320", "petits pois surgelés:400", "carotte:400", "sauce soja:40:ml"]),
  r("Shakshuka", "israélienne", ["œuf:8:piece", "pain pita:4:piece", "poivron rouge:500", "tomates concassées en conserve:2:piece", huile], { congelable: false }),
  r("Halloumi et boulgour", "levantine", ["halloumi:400", "boulgour:320", "aubergine:500", "tomate:300", "yaourt à la grecque:200"]),
  r("Risotto aux champignons", "italienne", ["parmesan:120", "chèvre frais:300", "riz arborio:320", "champignon de Paris:800", "vin blanc:100:ml"]),
  r("Lasagnes à la ricotta", "italienne", ["ricotta:400", "feuilles de lasagne:320", "épinards frais:800", "coulis de tomate:400", "emmental râpé:80"], { four: true }),
  r("Wraps aux œufs", "américaine", ["œuf:8:piece", "tortilla de blé:4:piece", "laitue:1:piece", "tomate:400", "mayonnaise:60"], froid),
  // poisson
  r("Saumon et riz au brocoli", "japonaise", ["pavé de saumon:520", "riz basmati:320", "brocoli:800", "sauce soja:40:ml"], poisson),
  r("Cabillaud à la tomate", "espagnole", ["filet de cabillaud:520", "pomme de terre à chair ferme:1000", "tomate:500", "poivron rouge:300", huile], poisson),
  r("Salade de thon", "française", ["thon au naturel:4:piece", "pâtes courtes:320", "tomate:500", "concombre:1:piece", "moutarde de Dijon:20", huile], froid),
  r("Curry de crevettes", "thaïlandaise", ["crevette crue:520", "riz thaï:320", "poivron rouge:800", "lait de coco:400:ml"], poisson),
  r("Merlu au citron", "grecque", ["filet de merlu:520", "orzo:320", "courgette:800", "citron:2:piece", huile], poisson),
  r("Lieu et poireaux", "française", ["filet de lieu noir:520", "pomme de terre à chair tendre:1000", "poireau:800", "crème fraîche légère:200:ml"], poisson),
  r("Moules au lait de coco", "vietnamienne", ["moule:520", "frites surgelées:1000", "poireau:500", "carotte:300", "lait de coco:200:ml"], poisson),
  r("Maquereau et semoule", "marocaine", ["filet de maquereau:520", "semoule de couscous:320", "carotte:500", "courgette:300", "harissa:15"], poisson),
  // viande
  r("Poulet au citron", "marocaine", ["cuisse de poulet:800", "semoule de couscous:320", "carotte:800", "citron:2:piece", huile]),
  r("Dinde à la crème", "française", ["filet de dinde:520", "riz blanc:320", "champignon de Paris:800", "crème liquide:200:ml"]),
  r("Bolognaise", "italienne", ["bœuf haché 5 %:520", "pâtes longues:320", "carotte:400", "tomates concassées en conserve:2:piece", "céleri branche:100"]),
  r("Chili con carne", "mexicaine", ["bœuf haché 15 %:520", "riz blanc:320", "poivron rouge:400", "tomates concassées en conserve:2:piece", "cumin:5"]),
  r("Porc au caramel", "vietnamienne", ["sauté de porc:520", "riz thaï:320", "haricot vert:800", "sauce nuoc-mâm:30:ml", "miel:20"]),
  r("Saucisses aux lentilles", "française", ["saucisse de Toulouse:520", "pomme de terre à chair ferme:1000", "carotte:500", "poireau:300", "moutarde à l'ancienne:20"]),
  r("Poulet yakitori", "japonaise", ["blanc de poulet:520", "riz basmati:320", "chou blanc:500", "carotte:300", "sauce soja:60:ml", "graines de sésame:10"]),
  r("Bœuf bourguignon", "française", ["bœuf à bourguignon:520", "pomme de terre à chair ferme:1000", "carotte:800", "vin rouge:200:ml"], { min: 45 }),
  r("Agneau aux légumes", "persane", ["sauté d'agneau:520", "riz basmati:320", "aubergine:500", "tomate:300", "yaourt nature:200"]),
  r("Poulet rôti aux légumes", "française", ["pilon de poulet:800", "pomme de terre à chair ferme:1000", "courgette:400", "poivron rouge:400", huile], { four: true }),
]
