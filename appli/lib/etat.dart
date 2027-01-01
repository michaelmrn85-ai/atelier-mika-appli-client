import 'dart:convert';
import 'mesure.dart';
import 'package:flutter/material.dart';
import 'api.dart';
import 'paiement_web.dart';
import 'push.dart';

/// Navigation globale : permet d'ouvrir la fenêtre de paiement de l'appli depuis n'importe où
final navCle = GlobalKey<NavigatorState>();

/// Montants en centimes (arrondis au centime ; le TTC est la référence, le HT s'en déduit : TTC / 1,2).
String euros(int c) {
  final neg = c < 0;
  final a = c.abs();
  final s = '${a ~/ 100},${(a % 100).toString().padLeft(2, '0')} €';
  return neg ? '− $s' : s;
}

int tvaDe(int ttc) => ttc - (ttc * 100 / 120).round();
int htDe(int ttc) => ttc - tvaDe(ttc); // le TTC est la référence, le HT s'en déduit (TTC / 1,2)

class Ligne {
  final String titre, detail, image, id; // id = dossier créé sur le serveur (même base que le site et la Gestion)
  final int prix, qte;
  final double rachat; // cartouches : bon d'achat possible pour les vides (macaron vert), déclaré après la commande si le client le choisit
  final int vides;
  Ligne(this.titre, this.detail, this.image, this.prix, {this.id = '', this.qte = 1, this.rachat = 0, this.vides = 0});
}

class Commande {
  final String numero, mode, creneau;
  final int total, payerEnLigne;
  final bool aPayer;
  Commande(this.numero, this.mode, this.creneau, this.total, {this.payerEnLigne = 0, this.aPayer = false});
}

/// État partagé de l'appli (panier, livraison, commande en cours, onglet affiché)
class Etat extends ChangeNotifier {
  final lignes = <Ligne>[];
  String mode = 'atelier'; // atelier | livraison | mondial
  int jour = 0, creneau = 2;
  String mondialMode = 'Point relais';
  int relais = 0;
  bool cagnotte = true; // le client peut décliner la déduction de sa cagnotte
  String rachatVides = 'atelier'; // rachat des vides : atelier | etiquette | non (rien n'est déduit aujourd'hui)
  void choisirRachat(String v) { rachatVides = v; notifyListeners(); }
  int credit = 0; // lu sur le compte du client (en centimes)
  int points = 0;
  double achats = 0; // achats en euros (factures payées) : carte de fidélité
  Map<String, dynamic>? profil;
  List<Map<String, dynamic>> factures = [], commandesWeb = [], devis = [];
  bool charge = false;
  Commande? commande;
  int onglet = 0;
  String? famille; // onglet Imprimer : famille ouverte (null = les 4 familles)

  int get sousTotal => lignes.fold(0, (a, l) => a + l.prix);
  // Livraison réelle (calculée par le serveur selon l'adresse et le poids)
  String mobile = '';
  String adresse = '', modeLivId = '', relaisId = '', cpRelais = '';
  int fraisLiv = 0;
  String? dateRetrait, heureRetrait; // créneau réel du serveur (AAAA-MM-JJ, HH:MM)
  bool retraitMontreverd = false; // jour réglé « Montréverd » dans Paramétrage (le samedi dès 2027)
  int get livraison => mode == 'atelier' ? 0 : fraisLiv;
  // Bon de bienvenue / crédit du compte : déduit automatiquement par le serveur à la commande
  int bonEnLigne = 0;
  int get reduction => !cagnotte ? 0 : (bonEnLigne < sousTotal + livraison ? bonEnLigne : sousTotal + livraison);
  int get total => sousTotal + livraison - reduction;

  /// Maquette AR : ligne du panier en cours de modification (« Modifier ») ; les lignes ajoutées ensuite prennent sa place
  String? remplace;
  int _pos = -1;
  void ajouter(Ligne l) {
    final i = remplace == null ? -1 : lignes.indexWhere((x) => x.id == remplace);
    remplace = null;
    if (i >= 0) {
      lignes[i] = l;
      _pos = i + 1;
    } else if (_pos >= 0 && _pos <= lignes.length) {
      lignes.insert(_pos++, l);
    } else {
      lignes.add(l);
    }
    notifyListeners();
  }

  void supprimer(int i) {
    lignes.removeAt(i);
    notifyListeners();
  }

  /// Maquette AR : la ligne recalculée par le serveur remplace l'ancienne (quantité changée dans le panier)
  void remplacer(int i, Ligne l) {
    if (i < 0 || i >= lignes.length) return;
    lignes[i] = l;
    notifyListeners();
  }

  void aller(int i) {
    _pos = -1;
    onglet = i;
    Mesure.ecran(i);
    notifyListeners();
  }

  void maj() => notifyListeners();

  /// Lit le compte du client sur le serveur (le même que le site) : profil, crédit, points, factures, commandes
  DateTime? majLe;
  bool _pushFait = false;
  Future<void> charger() async {
    if (!Api.connecte) return;
    final moi = await Api.get('/api/compte/moi');
    if (moi.statut == 401) {
      await Api.oublier();
      profil = null;
      notifyListeners();
      return;
    }
    if (moi.ok) {
      profil = Map<String, dynamic>.from(moi.m);
      final b = profil?['bienvenue'];
      bonEnLigne = b is Map ? centimes(b['montant']) : 0;
    }
    final d = await Api.get('/api/compte/documents');
    if (d.ok) {
      credit = centimes(d.m['credit']);
      points = (d.m['points'] is num) ? (d.m['points'] as num).round() : 0;
      achats = (d.m['achats'] is num) ? (d.m['achats'] as num).toDouble() : 0;
      factures = [for (final f in (d.m['factures'] as List? ?? [])) Map<String, dynamic>.from(f as Map)];
      devis = [for (final f in (d.m['devis'] as List? ?? [])) Map<String, dynamic>.from(f as Map)];
      commandesWeb = [for (final f in (d.m['web'] as List? ?? [])) Map<String, dynamic>.from(f as Map)];
      majLe = DateTime.now();
    }
    charge = true;
    // Le jeton de notification n'est renvoyé qu'une fois par session (le suivi en temps réel recharge toutes les 30 s)
    if (!_pushFait) {
      _pushFait = true;
      Push.enregistrer();
    }
    notifyListeners();
  }

  /// Relit les commandes en arrière-plan (sans l'écran « M ») : le suivi avance sans rouvrir l'appli
  bool _actualisation = false;
  Future<void> actualiserSuivi() async {
    if (_actualisation || !Api.connecte) return;
    _actualisation = true;
    try {
      final d = await Api.get('/api/compte/documents', silencieux: true);
      if (d.ok && d.m['web'] is List) {
        final neuf = [for (final f in (d.m['web'] as List)) Map<String, dynamic>.from(f as Map)];
        if (jsonEncode(neuf) != jsonEncode(commandesWeb)) {
          commandesWeb = neuf;
          notifyListeners();
        }
      }
    } catch (_) {
      // réseau coupé : on réessaie au prochain passage
    } finally {
      _actualisation = false;
    }
  }

  /// Coordonnées pour la commande : le compte connecté, sinon le visiteur
  String get emailCommande => (profil?['email'] ?? '').toString();
  String get telCommande => (profil?['telephone'] ?? '').toString();

  /// Valide la commande sur le serveur (finaliser) : elle arrive dans « Commandes web » de la Gestion.
  /// Retourne null si tout va bien, sinon le message d'erreur du serveur.
  String? urlPaiement;
  String? idCommande;
  bool attentePaiement = false, paye = false;
  /// Moyen de paiement choisi à l'écran Paiement : en_ligne | especes | virement | cheque | compte (accepté par le serveur selon le type de client)
  String moyen = 'en_ligne';
  /// Supports de com' retirés à l'atelier : le client paie en ligne l'acompte (prix d'achat TTC) ou la totalité. Montants en centimes, null = pas d'acompte pour cette commande.
  bool paiementTotal = false;
  ({int acompte, int reste})? acompteEst;
  /// Acompte 2027 (28/12/2026) : pros et associations peuvent l'envoyer par virement instantané (la fabrication démarre à réception)
  bool acompteVirement = false;
  /// RIB et montant à afficher après une commande avec acompte par virement instantané
  Map<String, dynamic>? virementAcompte;
  Future<void> estimerAcompte() async {
    acompteEst = null;
    final type = (profil?['type'] ?? 'particulier').toString();
    // Supports de com' : acompte pour tous ; cartouches : sauf compte différé ; administrations : jamais (Chorus Pro) ; livraison payée en ligne : rien
    if (lignes.isEmpty || type == 'administration' || moyen == 'chorus' || (mode != 'atelier' && moyen == 'en_ligne')) { acompteVirement = false; notifyListeners(); return; }
    final r = await Api.post('/api/acompte/estimer', {'ids': [for (final l in lignes) l.id], 'mode': mode == 'atelier' ? 'atelier' : 'domicile', 'typeClient': type, 'moyen': moyen, 'total': total / 100.0});
    if (r.ok && r.m['acompte'] != null) acompteEst = (acompte: centimes(r.m['acompte']), reste: centimes(r.m['reste']));
    if (acompteEst == null) { paiementTotal = false; acompteVirement = false; }
    if (moyen != 'en_ligne') paiementTotal = false;
    if (type == 'particulier') acompteVirement = false;
    notifyListeners();
  }

  /// Page de paiement de la banque DANS l'appli (écran de l'appli, sans navigateur ni page du site).
  /// À la fermeture (retour de la banque, bouton Abandonner ou retour arrière) : on vérifie le paiement, sinon « Paiement refusé ».
  static Future<bool> ouvrirPaiement(String url) async {
    final nav = navCle.currentState;
    if (nav == null) return false;
    final retourBanque = await nav.push<bool>(MaterialPageRoute(builder: (_) => PaiementWeb(url)));
    if (retourBanque != true) {
      // Le client a quitté la page de la banque : refus tout de suite, sans écran de vérification
      etat.echecPaiement = true;
      etat.maj();
      return true;
    }
    await etat._apresPaiement();
    return true;
  }

  bool verifPaiement = false;

  Future<void> _apresPaiement() async {
    verifPaiement = true;
    notifyListeners();
    for (var i = 0; i < 3 && !paye && !echecPaiement; i++) {
      await verifierPaiement();
      if (paye || echecPaiement) break;
      await Future.delayed(const Duration(milliseconds: 800));
    }
    verifPaiement = false;
    notifyListeners();
    if (!paye && !echecPaiement) {
      echecPaiement = true;
      notifyListeners();
    }
  }

  static String _abs(dynamic u) {
    final t = u.toString();
    return t.startsWith('http') ? t : '${Api.base}$t';
  }

  /// Ouvre la page de paiement sécurisée de la banque (Crédit Mutuel · Monetico) dans le navigateur ; null si tout va bien, sinon le message d'erreur
  Future<String?> relancerPaiement() async {
    if (idCommande == null) return 'Commande introuvable.';
    final pr = await Api.post('/api/paiement/creer', {'orderId': idCommande});
    if (!pr.ok || pr.m['url'] == null) return pr.erreur;
    urlPaiement = _abs(pr.m['url']);
    notifyListeners();
    ouvrirPaiement(urlPaiement!);
    return null;
  }

  /// Interroge le serveur : le paiement est-il arrivé ? (la commande n'entre dans la Gestion qu'une fois payée)
  Future<void> verifierPaiement() async {
    if (idCommande == null || paye) return;
    final r = await Api.get('/api/paiement/statut/$idCommande', silencieux: true);
    if (r.ok && r.m['etat'] == 'paye') {
      paye = true;
      notifyListeners();
      charger();
    } else if (r.ok && (r.m['etat'] == 'echec' || r.m['etat'] == 'abandonne')) {
      echecPaiement = true;
      notifyListeners();
    }
  }
  bool echecPaiement = false;

  // Panier tel qu'il était à la validation : remis tel quel si le paiement est refusé ou abandonné (le client ne perd rien)
  ({List<Ligne> lignes, bool cagnotte, int fraisLiv, String relaisId, String modeLivId})? _sauv;

  /// Paiement non abouti : le serveur remet la commande au panier, l'appli remet les produits dans le panier. true si tout est revenu.
  Future<bool> reprendrePanier() async {
    final s = _sauv;
    if (idCommande == null || s == null) return false;
    final r = await Api.post('/api/orders/$idCommande/reprendre-panier', {});
    if (!r.ok) return false;
    lignes..clear()..addAll(s.lignes);
    cagnotte = s.cagnotte;
    fraisLiv = s.fraisLiv;
    relaisId = s.relaisId;
    modeLivId = s.modeLivId;
    attentePaiement = false;
    paye = false;
    echecPaiement = false;
    urlPaiement = null;
    idCommande = null;
    _sauv = null;
    notifyListeners();
    charger();
    return true;
  }

  void oublierCommande() {
    commande = null;
    notifyListeners();
  }
  Future<String?> valider(String libelle, {required String nom, required String email, required String tel}) async {
    if (lignes.isEmpty || lignes.first.id.isEmpty) return 'Votre panier est vide.';
    final p = profil ?? {};
    final type = (p['type'] ?? 'particulier').toString();
    final liens = [for (final l in lignes.skip(1)) l.id];
    final corps = <String, dynamic>{
      'nom': nom,
      'email': email,
      'telephone': tel,
      'typeClient': type,
      if (type != 'particulier') 'siret': (p['siret'] ?? '').toString(),
      if (type != 'particulier') 'adresseFacturation': (p['adresse'] ?? '').toString(),
      'mode': mode == 'atelier' ? 'atelier' : 'domicile',
      'moyenPaiement': moyen,
      if (moyen == 'en_ligne' && paiementTotal) 'paiementTotal': true,
      if (acompteEst != null && !paiementTotal && acompteVirement) 'acompteMoyen': 'virement_instantane',
      'cagnotte': cagnotte,
      'notes': 'Commande passée depuis l’appli Android',
      if (liens.isNotEmpty) 'liens': liens,
      if (mode == 'atelier') ...{'dateRetrait': dateRetrait ?? '', 'heureRetrait': heureRetrait ?? ''} else ...{
        'adresse': adresse,
        if (relaisId.isNotEmpty) 'pointRelais': {'id': relaisId},
        if (cpRelais.isNotEmpty) 'cpRelais': cpRelais,
        if (modeLivId.isNotEmpty) 'modeLivraison': modeLivId,
      },
    };
    final r = await Api.post('/api/orders/${lignes.first.id}/finaliser', corps);
    if (!r.ok) return r.erreur;
    final j = r.m;
    // Vides à revendre choisies au panier : déclarées à l'atelier, le bon d'achat vient après son contrôle
    final aRacheter = [for (final l in lignes) if (l.rachat > 0 && l.id.isNotEmpty) l.id];
    if (aRacheter.isNotEmpty && rachatVides != 'non') {
      try {
        await Api.post('/api/rachat/declarer', {'commandes': aRacheter, 'mode': rachatVides == 'etiquette' ? 'etiquette' : 'atelier', 'source': 'appli'});
      } catch (_) {}
    }
    final du = centimes(j['aPayerEnLigne'] ?? j['totalDu']);
    final totalDu = centimes(j['totalDu']);
    urlPaiement = null;
    idCommande = '${j['id']}';
    paye = false;
    virementAcompte = null;
    final ac = j['acompte'];
    if (ac is Map && ac['moyen'] == 'virement_instantane') {
      final rb = await Api.get('/api/compte/rib');
      virementAcompte = {'montant': centimes(ac['montant']), 'reference': '${j['codeRetrait'] ?? j['id']}', if (rb.ok) ...Map<String, dynamic>.from(rb.m)};
    }
    attentePaiement = j['moyenPaiement'] == 'en_ligne' && du >= 1;   // dès 0,01 € (du est en centimes)
    if (attentePaiement) {
      final pr = await Api.post('/api/paiement/creer', {'orderId': j['id']});
      if (pr.ok && pr.m['url'] != null) urlPaiement = _abs(pr.m['url']);
    }
    commande = Commande((j['codeRetrait'] ?? j['id']).toString(), mode, libelle, totalDu, payerEnLigne: du, aPayer: urlPaiement != null);
    _sauv = (lignes: List<Ligne>.from(lignes), cagnotte: cagnotte, fraisLiv: fraisLiv, relaisId: relaisId, modeLivId: modeLivId);
    lignes.clear();
    paiementTotal = false;
    acompteVirement = false;
    acompteEst = null;
    cagnotte = true;
    fraisLiv = 0;
    relaisId = '';
    modeLivId = '';
    notifyListeners();
    charger();
    return null;
  }
}

final etat = Etat();

/// Jours de retrait proposés : les 4 prochains jours d'ouverture (fermé samedi et dimanche)
class Jour {
  final DateTime d;
  Jour(this.d);
  static const sem = ['Lun', 'Mar', 'Mer', 'Jeu', 'Ven', 'Sam', 'Dim'];
  static const mois = ['janv.', 'févr.', 'mars', 'avr.', 'mai', 'juin', 'juil.', 'août', 'sept.', 'oct.', 'nov.', 'déc.'];
  String get court => sem[d.weekday - 1];
  String get date => '${d.day} ${mois[d.month - 1]}';
  // mardi : fermeture à 14 h
  List<String> get creneaux {
    final fin = d.weekday == DateTime.tuesday ? 14 : 15;
    return [for (var h = 9; h < fin; h++) '$h h – ${h + 1} h'];
  }
}

List<Jour> prochainsJours() {
  final r = <Jour>[];
  var d = DateTime.now().add(const Duration(days: 1));
  while (r.length < 4) {
    if (d.weekday <= 5) r.add(Jour(d));
    d = d.add(const Duration(days: 1));
  }
  return r;
}
