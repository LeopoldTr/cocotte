// Des mots ordinaires à une lettre, ou à une lettre doublée, d'un mot d'allergène (« pulpe » et « poulpe », « amende » et « amande ») : ce ne sont pas des fautes.
// Tirés des 50 000 mots français et des 25 000 mots anglais les plus fréquents de FrequencyWords (hermitdave, OpenSubtitles 2018, licence CC BY-SA 4.0), de Ciqual et de vraies recettes ; à compléter quand un mot du lexique a un nouveau voisin.
export const ORDINAIRES = `
  abondante abundance aiguille alfred alger alight aligote amanda amante amende ancho anchor apnee apte arlette aryan bailey bannon banter baratte barely barkley barney barter batte battery batteur
  battez baxter bearer benite benito berger better bique bitter blondir blouse blu bonita bonte botter bouillonne boulon bourre bourree bourrer bourrin bousse braguette broche brochette brosse brouillon browne
  bugger burley burner buster buter butler butte cackle cafeine caffeine caisson callison calm calmer canal candle canela canelle canette cannellini cannette capella caplan cappella cara carb carele
  carelle carotin caserne cashed casher casse cenelle cerceau cerveau chantal charolaise cheeky cheery chere chevret chevrey chevrotine chouchoute clairet clery codage collage collin colomb colombe columbo comet
  conge congee contre contree cooke costard coucou cracher cracked crap creant creep creneau cretin crevant crocker croisait croisent croissante croquez dealer deballer decaler desoler devaler diary
  diwali donner dorado douche drague draguee dumping eloise entrain epouse epousee eprise epuise epuisee etoilee etripe famine farcie feat felt feuilleter financer financiere fleet florentine fontana
  forme forment founder fourbe fourmi fournee fourre fourree fourrer fraiser frasier friend frontal frottent fusille gachee gagne garcon garden gardion garson genisse genoese german geron gerson gober
  gordon gouffre gravier graviere gredin grillet grise grist groupe gueule guigne guinde guinee hammock hara hearing henning hiring homo hot howard ice jardiner katsu lacrosse lamia lange langer lavish
  ligue linge lopin machin madeline madre maillet malin malle manille manquee marble mardle marelle margin marin mariole marlon marple marquee martin martina martine martino marvin marylin masako masao
  maslin masquee massage mcdeere merlin merlyn mille mini modere moderee mollet monster moquee moray mortier mulled mullen muller muree muster nana nato non nuisette ogre orphee padding paget paire
  palin pandemie pandora pandore panier panne panneau panser pantry panzer pare parure patee patte pature penche penchee perce percee perchee percue peril perkin perrine perron perruche petrin pickled
  picole pinceau pipeau place plaide plaie plaine plaire plaise poison polack polisson porche pot potu poulie poupe pousson prairie praise preche prison pudina puking pulling pulpe purring putting
  querelle rachete rachetee requi resse rigate rigole riotte rosette rosettte rougeot rougit roulette saint salera salerez saler salez salman salomon salon saloon saluon samba sambar samoa sander sandra sandro sarthe sauron
  sauterie sauton sauvon savor savory seer selfish serre serree shuffle sicker sigle sloe snapped sniper soufflee souffler soufflez souffre souille souillee souple spatule sticker stillson stolen
  succion sulfate sultan sultane surgeon swollen tagine tahiti tajine tamaki tamara tantine tata tellin telling temper terrine tetine thine torte tortille toulon tourette tourne tournee tournon toute
  traite traitee troie truie trustee tueron turbo vacherie vianno waiting wanton warp whining whipping whirring writing
`.trim().split(/\s+/)
