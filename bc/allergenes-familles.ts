import { liste } from "./allergenes-mots.ts"
import type { Allergene } from "./types.ts"

// Les mots d'allergènes par familles d'aliments, en plus de ceux de allergenes-mots.ts : le nom d'un fromage, d'un poisson ou d'un plat ne dit pas toujours son allergène.
// Les noms viennent des taxonomies d'Open Food Facts (allergens, ingredients et categories, commit 30e84b56, licence ODbL), complétés par ceux de la table Ciqual de l'ANSES et par quelques plats et marques courants.
// Laissés de côté : les mots qui ont un autre sens en cuisine (« porter », « chinois », « barquette », « vive », « roti », « curly »). Aucune liste n'est complète : l'app et l'assistant le disent.
// Une expression couvre ses mots : elle porte aussi leurs allergènes (« pain perdu » garde le gluten du pain).
const famille = (mots: string, ...allergenes: Allergene[]) => ({ allergenes, mots: liste(mots) })

export const FAMILLES: { allergenes: Allergene[]; mots: string[] }[] = [
  // fromages
  famille(`abondance, appenzeller, asiago, banon, beaufort, brillat-savarin, brocciu, brousse, bryndza, burrate, cabécou, caciocavallo, caerphilly, cancoillotte, cantalet, chabichou, chaource, charolais, mâconnais, géromé, munster-géromé, chavignol, chevrotin, colby, cotija, coulommiers, crottin, danbo, emmenthal, emmentaler, époisses,
    fior di latte, fontal, fontina, fontine, graviera, halloumi, havarti, jarlsberg, kashkaval, kefalotyri, laguiole, langres, leerdammer, livarot, maasdam, manouri, maredsous, maroilles, marolles, mizithra, mont d'or, monterey jack, pepper jack, neufchâtel, ossau-iraty, oscypek, pélardon, pérail, picodon, pont-l'évêque, pouligny-saint-pierre,
    provola, quark, queso, queso fresco, raclette, reblochon, red leicester, rigotte, robiola, rocamadour, saint-félicien, saint-marcellin, saint-môret, saint-paulin, sainte-maure, saint agur, port salut, chaumes, salers, sbrinz, scamorza, selles-sur-cher, sérac, soumaintrain, stilton, stracchino, taleggio, telemea, tête de moine, tilsit, tome, trappiste, vacherin, valençay, wensleydale,
    bleu d'Auvergne, bleu de Bresse, bleu de Gex, bleu de Laqueuille, bleu de Sassenage, bleu de Septmoncel, bleu des Causses, bleu du Vercors, bresse bleu, bleu, blue cheese, carré frais, maquée, séré, kiri, vache qui rit, babybel, philadelphia, caprice des dieux, cheesy, cheddar cheese`, "lait"),
  // laitages, desserts et plats au lait
  famille(`ayran, dahi, lben, leben, filmjölk, smetana, crème fraiche, cremefraiche, curd, junket, yahourt, jogurt, labné, tzaziki, ktipiti, panir, ghi, milky, buttery, buttered, creamy, half-and-half, dulce de leche, confiture de lait, panna cotta, panacotta, pannacotta, glace vanille, glace à la vanille, glace au chocolat, boule de glace, cornet de glace,
    kinder, milka, liégeois, café liégeois, chocolat liégeois, fondue savoyarde, fondue suisse, fondue au fromage, welsh, tikka masala, butter chicken, alfredo, cacio e pepe, riz au lait, rice pudding`, "lait"),
  famille("sauce blanche, white sauce, sauce nantua, roux blanc, roux blond", "lait", "gluten"),
  famille("béarnaise, hollandaise, crema catalana, crème brûlée, crème caramel, crème renversée, crème aux œufs, œufs au lait, œufs à la neige, île flottante, flan, pudding", "lait", "oeufs"),
  // œufs et sauces montées
  famille("eufs, oeux, blancs en neige, battre les blancs, monter les blancs, fouetter les blancs, battre les jaunes, fouetter les jaunes, sabayon, zabaione, soufflé, okonomiyaki, ovalbumine, lysozyme, merengue, yolk", "oeufs"),
  famille("gribiche, sauce gribiche, sauce tartare, steak tartare, tartar sauce, sauce ravigote, dijonnaise, sauce burger, sauce cocktail, sauce samouraï, sauce andalouse, sauce algérienne, sauce mille-îles, thousand island, sauce ranch, coleslaw, piémontaise, salade russe", "oeufs", "moutarde"),
  // pâtes, pains et sandwichs
  famille(`bigoli, bucatini, busiate, calamarata, campanelle, capellini, casarecce, cavatappi, cavatelli, cheveux d'ange, conchiglie, corzetti, crozet, ditali, ditalini, fagottini, farfalle, fettuccine, fettucini, fusilli, garganelli, gemelli, linguettine, mafalde, mafaldine, orecchiette, orzo, paccheri, pappardelle, penne, rigatoni, risoni, stringozzi, strozzapreti, tagliatelle, tortiglioni, troccoli, trofie, vermicelli, ziti,
    lamian, somen, cous-cous, bulgour, atta, sooji, maida, semolina, durum, engrain, amidonnier, einkorn, emmer, farro, wheatgerm, wholewheat, oatmeal, porridge, corn flakes, weetabix, céréales du petit déjeuner`, "gluten"),
  famille(`sandwiche, hamburger, cheeseburger, hot-dog, bun, panini, kebab, döner, tartine, bruschetta, crostini, crouton, grissini, breadstick, flatbread, piadina, paratha, nan, lavash, matzah, matza, azyme, rusk, scone, crumpet, pumpernickel, chocolatine, fougasse, gâche, tacos, fajitas, burrito, quesadilla, calzone, flammekueche, flamiche, tarte flambée, breaded, battered, dough, nugget, tortilla de blé, crispbread`, "gluten"),
  famille("club sandwich, croque-madame, cheeseburger, vol-au-vent, bouchée à la reine", "gluten", "lait", "oeufs"),
  famille("pâtes fraîches, pâtes aux œufs, egg noodle, spätzle, spaetzle, quenelle", "gluten", "oeufs"),
  famille("croque", "gluten", "lait"),
  famille("vin du mâconnais, vin mâconnais", "sulfites"),
  famille("bagel, simit", "gluten", "sesame"),
  // plats enveloppés, frits ou en pâte
  famille("nem, rouleau impérial, samosa, dim sum, dumpling, pierogi, manti, pelmeni, knödel, friand, feuille de brick, feuille de bric, filo, phyllo, kadaif, pie, crust, pastry, batter, strudel, makroud", "gluten"),
  famille("beignet, churro, donut, doughnut, pithiviers, spéculoos, sablé, petit-beurre, gaufrette, wafer, waffle, boudoir, langue de chat, cigarette russe, palet breton, galette bretonne, shortbread, macaroon, brownie, blondie, cupcake, cheesecake, tart, pâtisserie, viennoiserie, chouquette, profiterole, chou à la crème, gougère, pâte à choux, éclair au chocolat, éclair au café, religieuse au chocolat, religieuse au café, paris-brest, saint-honoré, mille-feuille, millefeuille, kouign-amann, far breton, flan pâtissier, clafoutis, cannelé, canelé, madeleine, quatre-quarts, savarin, baba au rhum, panettone, pandoro, stollen, kouglof, pain perdu, french toast, blinis, fondant au chocolat, moelleux au chocolat, forêt-noire, fraisier, pastel de nata, charlotte aux fraises, charlotte au chocolat", "gluten", "lait", "oeufs"),
  // bières et sauces au malt
  famille("ale, pale ale, ipa, lager, stout, pilsner, gueuze, lambic, guinness", "gluten"),
  famille("viandox, maggi, cenovis, vegemite", "gluten", "celeri", "soja"),
  // noix, graines et tartinades
  famille("filbert, pralinoise, orgeat, frangelico, ferrero rocher, toblerone, rocher praliné, touron, turrón, turron, dragée, ajo blanco, ajoblanco, visitandine, kringle, treenut", "fruits_a_coque"),
  famille("korma", "fruits_a_coque", "lait"),
  famille("kinder bueno, kinder country", "fruits_a_coque", "lait", "gluten", "soja"),
  famille("galette des rois, gâteau basque, florentin, corne de gazelle, muhammara", "fruits_a_coque", "gluten"),
  famille("tarator", "fruits_a_coque", "sesame"),
  famille("skippy, dakatine, goober, reese, bamba, pindakaas, pinda, cacahuété, mole poblano, chouchou caramélisé", "arachides"),
  famille("snickers", "arachides", "lait"),
  famille("dan dan, sauce dan dan", "arachides", "sesame", "gluten", "soja"),
  famille("houmos, hoummous, hoummos, oumos, humus, tahina, thina, halwa, helva, gomashio, moutabal, mutabbal, mutabal, shichimi, togarashi, goma dare, babaganoush, baba ganousch, baba ghanouge", "sesame"),
  // poissons
  famille(`ablette, aiglefin, aigrefin, albacore, alose, anchoyade, barracuda, barramundi, baudroie, brème, capelan, carangue, chinchard, corégone, elbot, éperlan, esturgeon, flet, gardon, germon, grenadier, griset, grondin, hoki, lavaret, lingue, listao, lompe, loup, loup de mer, mahi-mahi, marlin, masago, merluche, omble, omble chevalier, orphie, pageot, pangasius, rascasse, requin, rollmops, sébaste, sprat, tacaud, vivaneau, thazard, filet d'empereur, filet de plie, filet de vive,
    accras, acras, bottarga, rillettes de la mer, rollmop, matjes, maki, chirashi, poke bowl, fish and chips, fishcake, kedgeree, colatura, pissalat, bagna cauda, puttanesca, nuoc nam, nuoc cham, nuocmam, sauce nem, sauce pour nems, lea perrins, perrins, bonito, katsuo, kamaboko, caesar,
    anglerfish, monkfish, bass, seabass, bream, seabream, carp, catfish, codfish, eel, flounder, grouper, gurnard, haddock, hake, john dory, ling, lingcod, mullet, perch, pike, pilchard, plaice, pollack, pollock, pout, ray, roe, rockfish, saithe, shark, smelt, snapper, sturgeon, swordfish, tilefish, whiting`, "poissons"),
  famille("poisson bleu, thon bleu, truite au bleu, carpe au bleu, brochet au bleu, lieu de ligne", "poissons"),
  famille("homard bleu, crabe bleu", "crustaces"),
  famille("vitello tonnato", "poissons", "oeufs"),
  famille("pissaladière", "poissons", "gluten"),
  famille("pan bagnat", "poissons", "gluten", "oeufs"),
  famille("waterzooi", "poissons", "lait", "celeri"),
  // crustacés et mollusques
  famille("étrille, araignée, cigale de mer, crawfish, crabmeat, langustas, gamberi, gambero, camarones, homardine, belacan, sambal, sauce armoricaine, sauce à l'armoricaine, sauce américaine, sauce nantua", "crustaces"),
  famille("tielle sétoise", "mollusques", "gluten"),
  famille("har gow", "crustaces", "gluten"),
  famille("jambalaya, gumbo", "crustaces", "celeri"),
  famille("tom yum, tom yam, laksa, crab stick, bâtonnet de crabe", "crustaces", "poissons"),
  famille("paella, assiette de la mer, plateau de la mer", "crustaces", "mollusques"),
  famille("zarzuela, cioppino, cocktail de la mer", "crustaces", "mollusques", "poissons"),
  famille("abalone, buccin, calamari, céphalopode, cephalopod, cockle, couteaux de mer, élédone, escallop, mollusk, murex, ormer, pulpo, supion, telline, amande de mer, clovisse, violet de mer, encre de sèche, moules marinières, clam chowder, sauce d'huître", "mollusques"),
  // soja et sauces d'Asie
  famille("soia, soyabean, tofou, tonyu, sojasun, lécithine, protéine végétale texturée, pst, gochujang, doenjang, douchi, doubanjiang, mapo, haricots noirs fermentés, mukimame, bean curd, chop suey", "soja"),
  famille("kikkoman, kecap manis, ketjap manis, sauce sukiyaki, sukiyaki, sauce yakitori, yakitori, sauce teriyaki, sauce soja, sauce soya, sauce d'huître", "soja", "gluten"),
  famille("hoisin, sauce hoisin, bulgogi, bibimbap", "soja", "gluten", "sesame"),
  // céleri, moutarde, lupin, sulfites
  famille("livèche, sofrito, sofregit, bloody mary, waldorf, salade waldorf, kub or, knorr, stock cube, chicken stock, beef stock, vegetable stock, fond de veau, fond de volaille, bolognaise, sauce barbecue", "celeri"),
  famille("moustarde, sénevé, sauce salade, french dressing, honey mustard, sauce barbecue, colombo, vadouvan, amora, maille, moutarde de Dijon", "moutarde"),
  famille("altramuces, tremoços, loupin", "lupin"),
  famille(`E220, E221, E222, E223, E224, E225, E226, E227, E228, métabisulfite, metabisulfite, bisulfite, dioxyde de soufre, sulfur dioxide, prosecco, crémant, cava, lambrusco, sangria, sherry, madeira, vermouth, martini, noilly prat, pineau, clairette, muscadet, riesling, chardonnay, sauvignon, merlot, beaujolais, sauternes, banyuls, macvin, rivesaltes, floc de gascogne, cider, hard cider, aceto balsamico, déglacer au blanc, sauce bourguignonne, sauce bordelaise, sauce marchand de vin, dried apricot, sultana, dried fruit`, "sulfites"),
]
