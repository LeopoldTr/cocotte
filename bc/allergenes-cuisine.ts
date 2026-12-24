// Le vocabulaire d'une phrase de cuisine qui ne parle que du plat : gestes, ustensiles, cuissons, quantités. Une étiquette (« sans gluten ») se croit dans un texte qui n'a que ces mots et des aliments.
// Liste fermée : un mot absent fait bloquer. N'y mets aucun mot qui compare, choisit, réserve ou désigne quelqu'un (« classique », « normal », « autre », « pour », « préférence », « sinon », « à part », « deux ») :
// « des pâtes sans gluten pour Lina, classiques pour les autres » apporte du gluten dans la session sans le nommer.
export const CUISINE = `
  abaisser ajouter arroser assaisonner assembler badigeonner blanchir braiser chauffer ciseler colorer concasser couper couvrir cuire cuisiner decouper deglacer deposer detailler disposer dorer dresser
  ebouillanter ecraser egoutter egrener emietter emincer enfourner enrober eplucher essorer etaler etuver evider faconner faire farcir finir fouetter frire garder garnir gratiner griller hacher huiler incorporer infuser laisser
  laver lier malaxer melanger mettre mijoter mixer mouiller napper parsemer passer petrir plier plonger pocher poeler porter pousser prechauffer preparer raper rechauffer refroidir remettre remuer repartir retourner revenir rincer rissoler rotir rouler
  saisir saler sauter saupoudrer secher servir suer tailler tartiner tiedir trancher verser
  ajoute coupe cuis egoutte fais laisse melange mets mixe prepare rechauffe sers verse ajoutez coupez cuisez egouttez faites laissez melangez mettez preparez servez versez
  chaud chaude froid froide tiede doux douce vif vive cru crue bouillant bouillante bouillie sale salee sucre sucree dore doree fondu fondue tendre ferme epais epaisse fin fine finement petit petite grand grande gros grosse
  al dente feu eau ebullition bouillir cuisson four poele casserole cocotte sauteuse wok saladier passoire plaque plat moule bol assiette couvercle micro onde vapeur bain marie frigo congelateur boite sachet hermetique
  temps minute min heure h jour seconde degre c g kg ml cl l cm mm cuillere cs cc tasse louche pincee poignee morceau cube de lamelle rondelle quartier tranche filet trait noisette zeste gousse brin feuille
  puis ensuite avant apres pendant dans sur sous hors environ jusqu ce cette ces son sa ses est sont tres bien tout toute simplement naturellement delicatement doucement rapidement immediatement aussitot ensemble
  sauce soupe salade garniture accompagnement recette version repas session gout parfum texture moelleux moelleuse gourmand gourmande reconfortant reconfortante onctueux onctueuse
  cook drain serve mix boil bake add stir warm hot cold until in on minutes easy quick creamy tasty bowl pan oven water
`
