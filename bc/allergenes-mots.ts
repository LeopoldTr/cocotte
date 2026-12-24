import type { Allergene } from "./types.ts"

// Les mots courants des 14 allergènes, en plus des noms et alias du catalogue (bc/allergenes-texte.ts les cherche tous dans les textes d'une recette).
// Accents, casse et pluriel final sont ignorés : une forme suffit. Une expression couvre ses mots : « beurre de cajou » n'est pas du beurre.
// Un plat qui contient l'allergène par définition (satay, houmous, béchamel) compte comme le mot : dans le doute, on bloque.
export const liste = (s: string) => s.split(",").map((x) => x.trim()).filter(Boolean)

export const MOTS: Record<Allergene, string[]> = {
  arachides: liste(`arachide, cacahuète, cacahouète, cacahuette, cacahouette, beurre de cacahouète, beurre de cacahuette, pâte de cacahuète, farine d'arachide, satay, saté, mafé, maafe, kung pao, gong bao, pad thaï, gado gado, fruits secs,
    peanut, groundnut, monkey nut, peanut butter, peanut flour`),
  fruits_a_coque: liste(`fruit à coque, noix, noisette, amande, pistache, cajou, anacarde, pécan, macadamia, cerneau, noix de pécan, noix de macadamia, noix du Brésil, noix de Grenoble, fruits secs, amandine, praliné, praline, pralin, nougat, nougatine,
    frangipane, massepain, calisson, macaron, financier, amaretti, amaretto, gianduja, nutella, baklava, dukkah, romesco, granola, muesli, pâte à tartiner, pâte d'amande, pâte de pistache, pâte de noisette,
    beurre d'amande, beurre de cajou, beurre de noix de cajou, beurre de noisette, beurre de pistache, crème d'amande, crème de cajou, crème de noix de cajou, crème de noisette, crème de pistache, lait d'amande, lait de noisette, lait de cajou, lait de noix de cajou, lait de noix,
    yaourt aux amandes, farine d'amande, farine de noisette, lait végétal, boisson végétale, fromage végétal, fromage vegan, fromage végan,
    nut, tree nut, walnut, almond, hazelnut, cashew, pecan, pistachio, brazil nut, marzipan, almond milk, cashew milk, almond butter, cashew butter, hazelnut butter, nut butter, almond flour`),
  lait: liste(`lait, laitier, produit laitier, laitage, lactose, lactosérum, petit-lait, babeurre, lait ribot, caséine, whey, beurre, beurrer, beurrez, beurrée, margarine, ghee, crème, crème végétale, crème d'amande, crème pâtissière, crème anglaise, chantilly, fromage, fromager, fromagère,
    yaourt, yogourt, yoghourt, petit-suisse, faisselle, skyr, kéfir, lassi, raïta, tzatziki, labneh, paneer, mozza, chèvre, brebis, gruyère, emmental, cheddar, gouda, édam, mimolette, cantal, roquefort, gorgonzola, camembert, brie, munster, morbier, tomme, saint-nectaire,
    fourme, pecorino, grana padano, provolone, manchego, stracciatella, boursin, cottage, feta, béchamel, mornay, aligot, tartiflette, gratin dauphinois, nutella, carbonara, quiche, croque-monsieur, cordon bleu, tiramisu, sauce béarnaise, sauce hollandaise, sauce césar, salade césar, chocolat blanc, pâte à tartiner,
    noix de beurre, noix de margarine, noix de ghee, noisette de beurre, beurre noisette, beurre couleur noisette, crêpe, gaufre, brioche, croissant, pancake, naan, un roux, le roux, du roux,
    milk, dairy, butter, cheese, cream, yogurt, yoghurt, buttermilk, custard, parmesan`),
  oeufs: liste(`œuf, ovoproduit, albumine, mayonnaise, mayo, aïoli, omelette, frittata, tortilla espagnole, tortilla de patatas, tortilla de pommes de terre, meringue, carbonara, quiche, shakshuka, chakchouka, tiramisu, mousse au chocolat, crème pâtissière, crème anglaise, crème d'amande, sauce béarnaise, sauce hollandaise, sauce césar, salade césar,
    salade niçoise, riz cantonais, rémoulade, tempura, blancs montés, en neige, dorure, crêpe, gaufre, brioche, pancake, génoise, macaron, escalope milanaise, œuf à la coque, egg, egg white, egg yolk, custard`),
  gluten: liste(`gluten, blé, épeautre, petit épeautre, orge, orge perlé, seigle, avoine, kamut, triticale, malt, froment, farine, fariner, farinez, farinée, pain, baguette, brioche, croissant, biscotte, biscuit, cookie, cracker, bretzel, gressin, croûton, toast, sandwich, burger, wrap, pita, naan, chapati, focaccia, ciabatta, bagel,
    pizza, pâte, pâtes, nouille, vermicelle, ramen, udon, soba, ravioli, raviole, cannelloni, tortellini, macaroni, gnocchi, lasagne, spaghetti, linguine, gyoza, wonton, samoussa, empanada, boulghour, bulgur, couscous, semoule, taboulé, ebly, chapelure, panure, paner, panez, pané, panée, cordon bleu, escalope milanaise,
    tempura, crumble, crêpe, gaufre, pancake, muffin, cake, gâteau, génoise, tarte, tartelette, tourte, quiche, feuilleté, croque-monsieur, tiramisu, béchamel, mornay, un roux, le roux, du roux, bière, seitan, granola, muesli, lait d'avoine, crème d'avoine, lait végétal, boisson végétale, teriyaki, hoisin, vinaigre de malt,
    wheat, spelt, barley, rye, oat, flour, bread, breadcrumbs, noodle, pasta, beer, soy sauce, oyster sauce, oat milk`),
  crustaces: liste(`crustacé, crevette, gambas, gamba, crabe, tourteau, araignée de mer, homard, langouste, langoustine, écrevisse, krill, scampi, bisque, fruit de mer, bouillabaisse, fumet, kimchi, pâte de crevette,
    crustacean, shrimp, prawn, crab, lobster, crayfish, langoustine, seafood, shellfish, shrimp paste`),
  mollusques: liste(`mollusque, moule, huître, palourde, coque, praire, bulot, bigorneau, couteau de mer, vongole, coquillage, poulpe, pieuvre, calamar, calmar, encornet, chipiron, seiche, encre de seiche, pétoncle, saint-jacques, st-jacques, noix de st-jacques, ormeau, escargot, fruit de mer,
    mollusc, mussel, clam, oyster, oyster sauce, scallop, squid, octopus, cuttlefish, whelk, snail, seafood, shellfish`),
  poissons: liste(`poisson, saumon, thon, cabillaud, morue, merlu, merlan, colin, lieu, lieu noir, lieu jaune, truite, sardine, maquereau, anchois, anchoïade, hareng, haddock, églefin, dorade, daurade, bar, loup de mer, lotte, sole, limande, filet de plie, carrelet, turbot, flétan, raie, rouget, espadon, sandre, brochet, carpe, perche, tilapia, panga,
    anguille, congre, mérou, mulet, saumonette, roussette, saint-pierre, bonite, filet de julienne, dos de julienne, brandade, tarama, caviar, poutargue, boutargue, surimi, bouillabaisse, fumet, sushi, sashimi, ceviche, gravlax, tapenade, dashi, katsuobushi, nuoc-mâm, nuoc mam, nam pla, garum, kimchi, sauce worcestershire, worcestershire, worcester,
    sauce césar, salade césar, salade niçoise, œufs de lompe, œufs de lump, œufs de saumon, œufs de truite, œufs de poisson, œufs de cabillaud, fish, salmon, tuna, cod, trout, mackerel, anchovy, anchovies, herring, halibut, sea bass, fish sauce`),
  soja: liste(`soja, soya, tofu, tempeh, miso, edamame, tamari, shoyu, teriyaki, hoisin, ponzu, natto, okara, yuba, lécithine de soja, lait de soja, lait végétal, boisson végétale, boisson au soja, crème de soja, crème soja, crème végétale, yaourt de soja, yaourt au soja, yaourt soja, dessert au soja, fromage végétal, fromage vegan, fromage végan,
    farine de soja, vermicelle de soja, pâte de soja, pâte à tartiner, nutella, chocolat blanc, soy, soybean, soy sauce, soy milk`),
  celeri: liste(`céleri, sel de céleri, céleri rémoulade, mirepoix, soffritto, bouillon, celery, celeriac, broth`),
  moutarde: liste(`moutarde, vinaigrette, rémoulade, savora, piccalilli, pickles, curry, mustard`),
  sesame: liste(`sésame, tahin, tahini, tahine, tehina, pâte de sésame, beurre de sésame, crème de sésame, gomasio, houmous, hummus, hommos, halva, zaatar, zahtar, furikake, dukkah, baba ganoush, baba ghanouj, hoisin, sesame`),
  sulfites: liste(`sulfite, anhydride sulfureux, vin, vinaigre, vinaigrette, cidre, champagne, porto, marsala, madère, xérès, choucroute, pickles, fruits secs, crème de balsamique, crème balsamique, sulphite, wine, vinegar`),
  lupin: liste(`lupin, farine de lupin, tramousse, lupine, lupini`),
}

// Un emoji dans un nom dit l'aliment aussi bien que son mot
export const EMOJIS: Record<string, string> = {
  "🥜": "cacahuète", "🥛": "lait", "🧀": "fromage", "🧈": "beurre", "🥚": "œuf", "🐟": "poisson", "🍣": "sushi", "🦐": "crevette", "🍤": "crevette panée", "🦞": "homard", "🦀": "crabe",
  "🦪": "huître", "🦑": "calamar", "🐙": "poulpe", "🍞": "pain", "🥖": "baguette", "🥐": "croissant", "🥞": "pancake", "🧇": "gaufre", "🍕": "pizza",
}

// Expressions qui contiennent un mot d'allergène sans en être : elles le couvrent. Seulement des sens sans ambiguïté.
export const NEUTRES = liste(`
  noix de coco, noix coco, noix muscade, noix pâtissière, noix de veau, noix de porc, noix de bœuf, noix de jambon, noix d'entrecôte, noix de joue, noisette d'agneau, noisette de porc, noisette de veau, noisette de chevreuil,
  taille d'une noix, taille d'une petite noix, taille d'une grosse noix, taille de noix, grosseur d'une noix, volume d'une noix, gros comme une noix, grosse comme une noix, taille d'une noisette, grosseur d'une noisette, couleur noisette, teinte noisette,
  pomme de terre amandine,
  lait de riz, crème de riz, yaourt de coco, yaourt coco, beurre de cacao, beurre de coco, haricot beurre, laitue beurre, crème de tartre, crème de marron, crème de châtaigne, crème de cassis, agneau de lait, cochon de lait, porcelet de lait, veau de lait, fromage de tête,
  coconut milk, coconut cream, rice milk, cocoa butter, butter bean, butter lettuce, cream of tartar, egg plant, oyster mushroom, rice vinegar,
  blé noir, farine de blé noir, farine de riz, farine de maïs, farine de sarrasin, farine de pois chiche, farine de coco, farine de châtaigne, farine de manioc, farine de tapioca, farine de teff, farine de millet, farine de sorgho, farine de quinoa, farine de lentille,
  pâtes de riz, pâtes de maïs, pâtes de lentilles, pâtes de pois chiches, nouilles de konjac, nouilles de patate douce, spaghetti de courgette, tagliatelles de courgette, tagliatelles de carotte, tagliatelles de légumes, tortilla de maïs,
  semoule de riz, semoule de chou-fleur, sucre semoule, couscous de chou-fleur, taboulé de chou-fleur, taboulé de quinoa, rice flour, corn flour, chickpea flour, coconut flour, rice noodle, corn tortilla,
  pâte de tomate, pâte de piment, pâte de gingembre, pâte d'ail, pâte de tamarin, pâte de datte, pâte de coing, pâte de fruit, pâte d'épices, pâte de harissa,
  grille-pain, couteau à pain, machine à pain, verre à vin, poêle à crêpes,
  gros bouillon, petit bouillon, premier bouillon, bouillon de cuisson, en mirepoix,
  obtenir une pâte, former une pâte, réduire en pâte, réduire en semoule, chou-fleur en semoule, pâte obtenue, riz soufflé, maïs soufflé, quinoa soufflé, sarrasin soufflé, millet soufflé, bo bun, araignée de porc, araignée de bœuf,
  poêlée de légumes, poêlée asiatique,
  au lieu de, au lieu d, au lieu du, au lieu des, au lieu que, dans un lieu, dans un lieu frais, en lieu sûr, en lieu sec, en lieu frais, avoir lieu, premier lieu, dernier lieu, lieu sec, lieu frais et sec,
  steak bleu, viande bleu, filet bleu, pavé bleu, magret bleu, tournedos bleu, onglet bleu, rumsteck bleu, cuisson bleu, cuit bleu, cuire bleu, saignant ou bleu, bleu ou saignant,
  bleu marine, bleu ciel, bleu clair, bleu foncé, bleu nuit, colorant bleu, torchon bleu, bol bleu, plat bleu, sac bleu, feu bleu, couvercle bleu, bac bleu, sachet bleu, bouchon bleu, ruban bleu, papier bleu, maïs bleu, curaçao bleu, lotus bleu, thé bleu,
  bœuf charolais, viande charolais, race charolais, vache charolais, entrecôte charolais, steak charolais, côte charolais, faux-filet charolais, rumsteck charolais, bavette charolais, bœuf de charolais, viande de charolais, race de charolais, vache de charolais, entrecôte de charolais, steak de charolais, côte de charolais, faux-filet de charolais, rumsteck de charolais, bavette de charolais, bœuf salers, viande salers, race salers, vache salers, entrecôte salers, steak salers, côte salers, faux-filet salers, rumsteck salers, bavette salers, bœuf de salers, viande de salers, race de salers, vache de salers, entrecôte de salers, steak de salers, côte de salers, faux-filet de salers, rumsteck de salers, bavette de salers,
  caviar d'aubergine,
  un moule, le moule, du moule, au moule, ce moule, chaque moule, petit moule, grand moule, moule à manqué, moule à charnière, moule à tarte, moule à gâteau, moule à cake, moule à muffin, moule à gratin, moule à brioche, moule à pain, moule à pizza, moule à madeleine, moule à quiche, moule à tourte, moule à crumble, moule individuel, moule rond, moule carré, moule rectangulaire, graisser les moules, moule en silicone, moule antiadhésif`)

// Un nom du catalogue qui, à côté de cet ingrédient, dit ce qu'on en fait : le jus d'un citron pressé n'a pas les sulfites de la bouteille
export const FAITS_MAISON: { ingredients: string[]; termes: string[] }[] = [
  { ingredients: ["citron", "citron vert"], termes: ["jus de citron"] },
  { ingredients: ["nouilles de riz"], termes: ["nouilles"] },
  { ingredients: ["jambon blanc", "jambon cru"], termes: ["jambon en dés", "dés de jambon", "allumettes de jambon"] },
]

// Un mot qui ne sert qu'à dire l'absence : « sans gluten » se croit dans une phrase ordinaire, « sans beurre » non
export const ETIQUETTES = ["gluten", "lactose"]

// Des plats qui se cuisinent aussi sans l'allergène qu'ils ont d'habitude : « pad thaï sans cacahuètes » se croit, « beurre sans lait » ou « houmous sans sésame » non
export const PLATS_SANS = liste("pad thaï, kung pao, mayonnaise, aïoli, quiche, crêpe, gaufre, pancake, brioche, gâteau, cake, muffin, cookie, carbonara, tiramisu, béchamel, flan, clafoutis, madeleine, granola, muesli, macaron, kimchi, paella, vinaigrette, curry")

// Le nom de l'allergène lui-même : à côté d'un produit, « sans » + ce nom vaut pour le produit (« pain sans gluten »)
export const GENERIQUES: Record<Allergene, string[]> = {
  arachides: ["arachide", "cacahuète", "peanut"],
  fruits_a_coque: ["fruit à coque", "nut", "tree nut"],
  lait: ["lait", "laitage", "produit laitier", "milk", "dairy"],
  oeufs: ["œuf", "egg"],
  gluten: ["gluten"],
  crustaces: ["crustacé"],
  mollusques: ["mollusque"],
  poissons: ["poisson", "fish"],
  soja: ["soja", "soy"],
  celeri: ["céleri", "celery"],
  moutarde: ["moutarde", "mustard"],
  sesame: ["sésame", "sesame"],
  sulfites: ["sulfite", "sulphite"],
  lupin: ["lupin"],
}
