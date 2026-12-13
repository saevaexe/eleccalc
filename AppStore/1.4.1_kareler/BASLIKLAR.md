# ElecCalc 1.4.1 — App Store kareleri: başlıklar ve GPT tarifi

Tarih: 2026-12-13 · Durum: ELC-148/149 düzeltmeleri işlendi, Codex tekrar kontrolü bekliyor

Ham ekranlar: `~/MyApp/Screenshots/AppStoreMasterRaw/1.4.1/<dil>/` (iPhone 6.9", 1320×2868).
Diller: en, tr, de, fr, es, it, pt-BR, ja, zh-Hans, ko.

## Kare sırası (kullanıcı onaylı 2026-12-13)

| Kare | Ham dosya(lar) | Etiket |
|---|---|---|
| 1 | `circuitReport.png` + `circuitVerification.png` | PRO |
| 2 | `cableSection.png` | ÜCRETSİZ |
| 3 | `shortCircuit.png` | PRO |
| 4 | `home.png` | — |
| 5 | `formulaReference.png` | — |

Yedek ham: `cv_end.png` (devre doğrulama alt kartları + "PDF rapor" düğmesi).

## Metin kuralları (iddia sınırları)

- "Uyumlu / compliant / 準拠" yok. Doğru ifade: her kontrol için IEC 60364 **referansı** gösterilir (dört madde + Ek G; "her kontrolde madde" denmez — ELC-148).
- "Tek ekran / one screen / 一屏完成" yok (kaydırmasız görünüm çağrıştırır); 1. kare alt satırı yalnız beş kontrolü sayar.
- 3. kare alt satırı ham karede görünenle eşleşir (Ik1 min ile başlar, Ik3 max görünmez — ELC-149).
- PRO özellikleri PRO etiketiyle; kablo kesiti ücretsiz etiketiyle.
- Başlık en çok 5 kelime, tek fikir (CJK'da kısa tek cümle). Alt satır tek cümle.
- Terimler uygulamadaki metinlerle aynı (Localizable.xcstrings).

## Başlıklar

Biçim: **Başlık** · alt satır · [1. karede ayrıca dayanak rozeti]

### en
1. **Five circuit checks, one PDF** · Overload, voltage drop, trip threshold, thermal withstand and breaking capacity. · [IEC 60364 reference per check]
2. **Cable size, free** · Ampacity and voltage drop together, and which one decides.
3. **Short-circuit protection checks** · Ik1 min, trip threshold, thermal withstand and breaking capacity.
4. **16 tools in one app** · Transformer, motor, compensation, grounding, lighting and more.
5. **See the formulas** · Searchable formula reference; formulas shown on result cards.
Etiketler: PRO · FREE

### tr
1. **Beş kontrol, tek PDF** · Aşırı yük, gerilim düşümü, ani açma, termik dayanım ve kesme kapasitesi. · [Her kontrol için IEC 60364 referansı]
2. **Kablo kesiti ücretsiz** · Taşıma kapasitesi ve gerilim düşümü birlikte; belirleyeni görürsün.
3. **Kısa devre koruma kontrolleri** · Ik1 min, ani açma eşiği, termik dayanım ve kesme kapasitesi.
4. **Tek uygulamada 16 araç** · Trafo, motor, kompanzasyon, topraklama, aydınlatma ve dahası.
5. **Formülleri gör** · Aranabilir formül listesi; sonuç kartlarında formül.
Etiketler: PRO · ÜCRETSİZ

### de
1. **Fünf Prüfungen, ein PDF** · Überlast, Spannungsfall, Auslöseschwelle, Kurzschlussfestigkeit und Schaltvermögen. · [IEC 60364 – Verweis je Prüfung]
2. **Kabelquerschnitt gratis** · Strombelastbarkeit und Spannungsfall zusammen – mit dem maßgebenden Kriterium.
3. **Kurzschlussschutz prüfen** · Ik1 min, Auslöseschwelle, thermische Kurzschlussfestigkeit und Schaltvermögen.
4. **16 Werkzeuge, eine App** · Transformator, Motor, Kompensation, Erdung, Beleuchtung und mehr.
5. **Formeln auf einen Blick** · Durchsuchbare Formelsammlung; Formeln direkt auf den Ergebniskarten.
Etiketler: PRO · KOSTENLOS

### fr
1. **Cinq vérifications, un PDF** · Surcharge, chute de tension, déclenchement, tenue thermique et pouvoir de coupure. · [Référence IEC 60364 pour chaque vérification]
2. **Section de câble gratuite** · Courant admissible et chute de tension ensemble, avec le critère déterminant.
3. **Vérifications en court-circuit** · Ik1 min, seuil de déclenchement, tenue thermique et pouvoir de coupure.
4. **16 outils, une appli** · Transformateur, moteur, compensation, mise à la terre, éclairage et plus.
5. **Les formules en clair** · Recherchez une formule ou consultez-la dans les résultats.
Etiketler: PRO · GRATUIT

### es
1. **Cinco comprobaciones, un PDF** · Sobrecarga, caída de tensión, disparo, resistencia térmica y poder de corte. · [Referencia a IEC 60364 en cada comprobación]
2. **Sección de cable gratis** · Capacidad de corriente y caída de tensión a la vez, con el criterio determinante.
3. **Comprobaciones ante cortocircuitos** · Ik1 mín, umbral de disparo, resistencia térmica y poder de corte.
4. **16 herramientas, una app** · Transformador, motor, compensación, puesta a tierra, iluminación y más.
5. **Las fórmulas, a la vista** · Formulario con búsqueda; fórmulas en las tarjetas de resultado.
Etiketler: PRO · GRATIS

### it
1. **Cinque verifiche, un PDF** · Sovraccarico, caduta di tensione, intervento, tenuta termica e potere di interruzione. · [Riferimento alla IEC 60364 per ogni verifica]
2. **Sezione cavi gratis** · Portata e caduta di tensione insieme, con il criterio determinante.
3. **Verifiche in caso di cortocircuito** · Ik1 min, soglia di intervento, tenuta termica e potere di interruzione.
4. **16 strumenti, un'app** · Trasformatore, motore, rifasamento, messa a terra, illuminazione e altro.
5. **Formule in chiaro** · Formulario con ricerca; formule sulle schede dei risultati.
Etiketler: PRO · GRATIS

### pt-BR
1. **Cinco verificações, um PDF** · Sobrecarga, queda de tensão, disparo, suportabilidade térmica e capacidade de interrupção. · [Referência à IEC 60364 em cada verificação]
2. **Seção do cabo grátis** · Capacidade de corrente e queda de tensão juntas, com o critério determinante.
3. **Verificações de curto-circuito** · Ik1 mín, limiar de disparo, suportabilidade térmica e capacidade de interrupção.
4. **16 ferramentas, um app** · Transformador, motor, correção do fator de potência, aterramento, iluminação e mais.
5. **Fórmulas à vista** · Lista de fórmulas com busca; fórmulas nos cartões de resultado.
Etiketler: PRO · GRÁTIS

### ja
1. **5つの検証を1つのPDFに** · 過負荷・電圧降下・瞬時引外し・短絡時の熱的耐量・遮断容量。 · [各項目にIEC 60364の参照先を表示]
2. **ケーブルサイズは無料** · 許容電流と電圧降下を同時に確認し、どちらで決まったかを表示。
3. **短絡時の保護を確認** · Ik1 min、瞬時引外ししきい値、短絡時の熱的耐量、遮断容量。
4. **16のツールを1つに** · 変圧器、モーター、力率改善、接地、照明など。
5. **公式が見える** · 検索できる公式集。結果カードにも公式を表示。
Etiketler: PRO · 無料

### zh-Hans
1. **五项校验，一份 PDF** · 过载、电压降、瞬时脱扣、短路热稳定和分断能力。 · [每项均标注 IEC 60364 参考出处]
2. **电缆截面，免费** · 同时校核载流量和电压降，并标明决定条件。
3. **短路保护校验** · Ik1 min、瞬时脱扣阈值、短路热稳定和分断能力。
4. **16 个工具，一个应用** · 变压器、电机、无功补偿、接地、照明等。
5. **公式一目了然** · 可搜索的公式库；结果卡片上也显示公式。
Etiketler: PRO · 免费

### ko
1. **다섯 가지 검증을 PDF 하나로** · 과부하, 전압강하, 순시 트립, 단락 열적 내량, 차단 용량. · [항목별 IEC 60364 참조 정보]
2. **케이블 단면적은 무료** · 허용전류와 전압강하를 함께 확인하고 결정 기준을 표시.
3. **단락 보호 검토** · Ik1 min, 순시 트립 임계값, 단락 열적 내량, 차단 용량.
4. **16가지 도구를 한 앱에** · 변압기, 모터, 역률 보상, 접지, 조명 등.
5. **공식을 한눈에** · 검색 가능한 공식 목록, 결과 카드에도 공식 표시.
Etiketler: PRO · 무료

---

## GPT tarifi (ChatGPT'ye yapıştırılacak)

> ElecCalc adlı bir iOS elektrik hesap uygulaması için App Store ekran görüntüsü seti tasarlamanı istiyorum. Tüm görsel kararlar (yerleşim, renk, yazı tipi, cihaz çerçevesi olup olmayacağı, kırpma, yakınlaştırma, etiket biçimi) senin.
>
> Teslim: 5 kare, her biri 1320×2868 piksel PNG. Önce İngilizce seti tasarla; onaylanınca aynı tasarım 9 dile daha (tr, de, fr, es, it, pt-BR, ja, zh-Hans, ko) yalnız metin ve ekran değişerek uygulanacak. Bu yüzden düzen, uzun Almanca başlıklara ve CJK metne de sığmalı.
>
> Kitle: elektrik mühendisleri, elektrikçiler, teknisyenler. Ton: teknik, sade, güven veren; süs yok.
>
> Ekte her karenin ham ekran görüntüsü var (dosya adları aşağıda). Ekran içeriğini değiştirme, yeniden çizme, sayı uydurma; yalnız gerçek ekranı kullan (kırpabilir, büyütebilirsin).
>
> Sınırlar:
> - Arama sonucunda kare ~115 pt genişlikte görünür: 1. karenin başlığı bu boyutta okunabilmeli.
> - Başlık ve alt satır metinlerini harfiyen kullan, kısaltma ya da ekleme yapma.
> - 1. ve 3. karede "PRO", 2. karede "FREE" etiketi görünmeli.
> - 1. karede başlığa ek olarak kısa bir dayanak rozeti var (metni aşağıda).
> - "Uyumlu", "sertifikalı", "onaylı" gibi bir ifade ekleme.
>
> Kareler (İngilizce):
> 1. Ham: circuitReport.png (PDF raporu) ve circuitVerification.png (kontrol kartları). Başlık: "Five circuit checks, one PDF". Alt satır: "Overload, voltage drop, trip threshold, thermal withstand and breaking capacity." Rozet: "IEC 60364 reference per check". Etiket: PRO.
> 2. Ham: cableSection.png. Başlık: "Cable size, free". Alt satır: "Ampacity and voltage drop together, and which one decides." Etiket: FREE.
> 3. Ham: shortCircuit.png. Başlık: "Short-circuit protection checks". Alt satır: "Ik1 min, trip threshold, thermal withstand and breaking capacity." Etiket: PRO.
> 4. Ham: home.png. Başlık: "16 tools in one app". Alt satır: "Transformer, motor, compensation, grounding, lighting and more."
> 5. Ham: formulaReference.png. Başlık: "See the formulas". Alt satır: "Searchable formula reference; formulas shown on result cards."
>
> Önce kısa bir tasarım önerisi yaz (yerleşim, renkler, yazı tipi, her karede ekranın nasıl kullanılacağı), sonra 1. kareyi üret.
