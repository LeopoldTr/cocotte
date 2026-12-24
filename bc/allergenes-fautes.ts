// Des mots ordinaires à une lettre d'un mot d'allergène (« pulpe » et « poulpe », « amende » et « amande ») : ce ne sont pas des fautes.
// Tirés des 50 000 mots français et des 25 000 mots anglais les plus fréquents de FrequencyWords (hermitdave, OpenSubtitles 2018, licence CC BY-SA 4.0), de Ciqual et de vraies recettes ; à compléter quand un mot du lexique a un nouveau voisin.
export const ORDINAIRES = `
  abondante abundance aiguille alfred alight aligote amanda amante amende ancho anchor arlette bailey banter barely barkley barney barter batte battery batteur battez baxter benite benito berger better
  bique bitter bonita bonte botter bourre bourree bourrer bourrin braguette broche brosse brouillon browne bugger burley burner buster buter butler butte cackle cafeine caisson calmer canal candle
  canela canelle cannellini caplan carele caserne cashed casher cerceau cerveau chantal cheeky cheery chere chevrey chevrotine chouchoute clery colomb colombe columbo conge congee contre cooke costard
  coucou cracher cracked creant creneau crevant crocker croissante diwali dorado douche drague draguee dumping entrain famine farcie feuilleter financer financiere florentine fontana forme forment
  founder fourbe fourmi fourre fourree fourrer fraiser frasier friend frontal fusille garcon garden gardion garson genoese german geron gerson gober gordon gravier grise grist groupe gueule guigne
  guinde guinee hearing howard jardiner katsu lamia lange langer lavish ligue linge lopin machin madeline madre maillet malin malle manille manquee marelle margin marin marlon marquee martin martina
  martine martino marvin marylin masako masao masquee merlin merlyn modere mollet monster moquee moray mortier mulled mullen muller muster nuisette orphee padding paire palin pandora pandore panier
  panser pantry panzer parure pature penche perce percee perchee percue peril perkin perrine perron petrin pickled picole pinceau pipeau place plaide plaie plaine plaire plaise poison polack polisson
  porche poulie poupe pousson prairie praise preche pulpe querelle requi rougit salman salomon salon saloon saluon samba sambar samoa sander sandra sandro sarthe sauron sauterie sauton sauvon savor
  savory shuffle sicker sigle snapped soufflee souffler soufflez souffre spatule sticker stolen sulfate sultan sultane surgeon swollen tagine tahiti tajine tamaki tamara tantine tellin telling temper
  thine torte tortille toulon tourne tournon toute traite troie truie tueron turbo vacherie waiting wanton whining writing
`.trim().split(/\s+/)
