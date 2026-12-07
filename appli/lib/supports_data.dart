// Généré depuis les tarifs du site (flyers et cartes de visite) : prix TTC indicatifs, le serveur recalcule le prix définitif à l envoi.
class Sup {
  final String cle, label, papier, delai;
  final List<double> recto, rv; // rv vide = pas de recto-verso
  const Sup(this.cle, this.label, this.papier, this.delai, this.recto, this.rv);
}

const supports = <Sup>[
  Sup('flyer_a6', 'Flyers A6', '', '5 jours', [26.9,27.9,30.9,37.9,41.9], [26.9,28.9,33.9,43.9,46.9]),
  Sup('flyer_a6_350', 'Flyers A6 350 g mat', '', '5 jours', [33.9,36.9,44.9,57.9,69.9], [34.9,37.9,49.9,57.9,74.9]),
  Sup('flyer_a5', 'Flyers A5', '', '5 jours', [27.9,28.9,36.9,51.9,62.9], [28.9,31.9,43.9,62.9,69.9]),
  Sup('carte_droit', 'Cartes de visite — coins droits', '', '72 h', [15.9,16.9,25.9,29.9,35.9], [23.9,24.9,27.9,31.9,42.9]),
  Sup('carte_arrondi', 'Cartes de visite — coins arrondis', '', '72 h', [35.9,37.9,39.9,50.9,66.9], [35.9,37.9,39.9,50.9,66.9]),
  Sup('carte_droit_mat', 'Cartes de visite pelliculées mat', 'Couché demi-mat 350 g, pelliculage mat', 'environ 3 jours', [29.9,31.9,36.9,44.9,53.9], [29.9,31.9,36.9,44.9,53.9]),
  Sup('carte_droit_or', 'Cartes de visite dorure or, recto', 'Couché demi-mat 350 g, dorure or sur le recto', 'environ 9 jours', [76.9,82.9,103.9,131.9,184.9], []),
  Sup('carte_droit_3d', 'Cartes de visite vernis 3D relief, recto', 'Couché demi-mat 350 g, vernis 3D en relief sur le recto', 'environ 9 jours', [68.9,73.9,84.9,106.9,149.9], []),
  Sup('carte_recycle', 'Cartes de visite papier recyclé', 'Recyclé 300 g', 'environ 3 jours', [33.9,35.9,42.9,52.9,74.9], [33.9,35.9,42.9,52.9,74.9]),
  Sup('carte_mais', 'Cartes de visite papier maïs', 'Maïs 350 g', 'environ 3 jours', [33.9,37.9,45.9,60.9,91.9], [33.9,37.9,45.9,60.9,91.9]),
  Sup('carte_kraft', 'Cartes de visite papier kraft, recto', 'Kraft 283 g, impression au recto', 'environ 3 jours', [33.9,35.9,42.9,52.9,76.9], []),
  Sup('carte_rives_text', 'Cartes de visite Rives texturé', 'Rives texturé 250 g', 'environ 3 jours', [35.9,40.9,54.9,77.9,127.9], [35.9,40.9,54.9,77.9,127.9]),
  Sup('carte_rives_design', 'Cartes de visite Rives design', 'Rives design 250 g', 'environ 3 jours', [35.9,40.9,52.9,72.9,117.9], [35.9,40.9,52.9,72.9,117.9]),
  Sup('carte_ble', 'Cartes de visite papier blé', 'Blé 300 g', 'environ 3 jours', [37.9,44.9,60.9,93.9,153.9], [37.9,44.9,60.9,93.9,153.9]),
  Sup('carte_chanvre', 'Cartes de visite papier chanvre', 'Chanvre 320 g', 'environ 3 jours', [37.9,44.9,62.9,95.9,160.9], [37.9,44.9,62.9,95.9,160.9]),
  Sup('carte_carre', 'Cartes de visite carrées 6,5 × 6,5 cm', 'Couché demi-mat 350 g', 'environ 3 jours', [23.9,25.9,27.9,32.9,40.9], [23.9,25.9,27.9,32.9,40.9]),
  Sup('carte_rond', 'Cartes de visite rondes 6 cm', 'Couché demi-mat 350 g', 'environ 3 jours', [27.9,30.9,37.9,50.9,65.9], [27.9,30.9,37.9,50.9,65.9]),
  Sup('flx_a6_90', 'Flyers A6 Offset 90 g', 'Offset 90 g', 'environ 5 jours', [31.9,32.9,39.9,50.9,70.9], [31.9,32.9,39.9,50.9,70.9]),
  Sup('flx_a6_135', 'Flyers A6 Couché 135 g', 'Couché 135 g', 'environ 5 jours', [26.9,27.9,30.9,37.9,41.9], [26.9,28.9,33.9,43.9,46.9]),
  Sup('flx_a6_170', 'Flyers A6 Couché demi-mat 170 g', 'Couché demi-mat 170 g', 'environ 5 jours', [32.9,34.9,43.9,57.9,84.9], [32.9,34.9,43.9,57.9,84.9]),
  Sup('flx_a6_250', 'Flyers A6 Couché 250 g', 'Couché 250 g', 'environ 5 jours', [31.9,34.9,41.9,56.9,87.9], [31.9,34.9,41.9,56.9,87.9]),
  Sup('flx_a6_350', 'Flyers A6 Couché demi-mat 350 g', 'Couché demi-mat 350 g', 'environ 5 jours', [33.9,36.9,44.9,57.9,69.9], [34.9,37.9,49.9,57.9,74.9]),
  Sup('flx_a5_135', 'Flyers A5 Couché 135 g', 'Couché 135 g', 'environ 5 jours', [27.9,28.9,36.9,51.9,62.9], [28.9,31.9,43.9,62.9,69.9]),
  Sup('flx_a5_170', 'Flyers A5 Couché demi-mat 170 g', 'Couché demi-mat 170 g', 'environ 5 jours', [34.9,41.9,57.9,88.9,137.9], [34.9,41.9,57.9,88.9,137.9]),
  Sup('flx_a5_250', 'Flyers A5 Couché 250 g', 'Couché 250 g', 'environ 5 jours', [34.9,40.9,57.9,82.9,137.9], [34.9,40.9,57.9,82.9,137.9]),
  Sup('flx_a5_350', 'Flyers A5 Couché demi-mat 350 g', 'Couché demi-mat 350 g', 'environ 5 jours', [36.9,41.9,57.9,76.9,112.9], [37.9,46.9,59.9,87.9,121.9]),
  Sup('flx_dl_135', 'Flyers DL (9,9 × 21 cm) Couché 135 g', 'Couché 135 g', 'environ 5 jours', [26.9,27.9,31.9,41.9,49.9], [27.9,30.9,37.9,49.9,53.9]),
  Sup('flx_dl_170', 'Flyers DL (9,9 × 21 cm) Couché demi-mat 170 g', 'Couché demi-mat 170 g', 'environ 5 jours', [32.9,36.9,48.9,67.9,67.9], [32.9,36.9,48.9,67.9,67.9]),
  Sup('flx_dl_250', 'Flyers DL (9,9 × 21 cm) Couché 250 g', 'Couché 250 g', 'environ 5 jours', [31.9,36.9,47.9,66.9,84.9], [31.9,36.9,47.9,66.9,84.9]),
  Sup('flx_dl_350', 'Flyers DL (9,9 × 21 cm) Couché demi-mat 350 g', 'Couché demi-mat 350 g', 'environ 5 jours', [34.9,37.9,49.9,59.9,87.9], [36.9,40.9,54.9,69.9,93.9]),
  Sup('flx_a4_170', 'Flyers A4 Couché demi-mat 170 g', 'Couché demi-mat 170 g', 'environ 5 jours', [41.9,53.9,83.9,139.9,185.9], [41.9,53.9,83.9,139.9,185.9]),
  Sup('flx_a4_250', 'Flyers A4 Couché 250 g', 'Couché 250 g', 'environ 5 jours', [40.9,51.9,84.9,139.9,140.9], [40.9,51.9,84.9,139.9,140.9]),
  Sup('flx_a4_350', 'Flyers A4 Couché demi-mat 350 g', 'Couché demi-mat 350 g', 'environ 5 jours', [50.9,64.9,93.9,131.9,158.9], [50.9,64.9,93.9,131.9,158.9]),
  Sup('flx_a6_pel', 'Flyers A6 pelliculés', 'Couché 250 g, pelliculage recto-verso', 'environ 5 jours', [40.9,46.9,63.9,66.9,106.9], [40.9,46.9,63.9,66.9,106.9]),
  Sup('flx_a5_pel', 'Flyers A5 pelliculés', 'Couché 250 g, pelliculage recto-verso', 'environ 5 jours', [43.9,54.9,70.9,118.9,196.9], [43.9,54.9,70.9,118.9,196.9]),
  Sup('flx_dl_pel', 'Flyers DL (9,9 × 21 cm) pelliculés', 'Couché 250 g, pelliculage recto-verso', 'environ 5 jours', [40.9,47.9,56.9,87.9,143.9], [40.9,47.9,56.9,87.9,143.9]),
  Sup('flx_a4_pel', 'Flyers A4 pelliculés', 'Couché 250 g, pelliculage recto-verso', 'environ 5 jours', [56.9,62.9,119.9,198.9,369.9], [56.9,62.9,119.9,198.9,369.9]),
];
