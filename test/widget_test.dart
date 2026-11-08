import 'package:budget_app/text_utils.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('libellés nettoyés', () {
    expect(cleanLabel('CB  CARREFOUR MARKET 21/10'), 'Carrefour Market');
    expect(cleanLabel('PRLV SEPA FREE MOBILE'), 'Free Mobile');
    expect(cleanLabel('VIR SEPA RECU LYDIA'), 'Lydia');
    expect(cleanLabel('VIRGIN MOBILE'), 'Virgin Mobile');
    expect(cleanLabel('RETRAIT DAB'), 'Retrait Dab');
    expect(
        cleanLabel('PRELVT SEPA RECU D/O CONFRERE PRLV SEPA WORKLIFE ICS.NL48ZZZ342764500000 .RUM.S2GGQTZFCF2KBVQ9 SDR629392497866'),
        'Worklife');
    expect(cleanLabel('Prelvt Sepa Recu D/o Confrere Prlv Sepa Worklife Ics.nl48zzz342764500000 .rum.s2ggqtzfcf2kbvq9 Sdr629392497866'),
        'Worklife');
    expect(cleanLabel('CB SUSHI 8 20/10/26'), 'Sushi 8');
    expect(cleanLabel('VIREMENT PERMANENT VIR.PERMANENT LA RHONELLE IMMOB'), 'La Rhonelle Immob');
    expect(cleanLabel('VIREMENT SEPA RECU VIREMENT CAPGEMINI TECHNOLOGY S'), 'Capgemini Technology S');
    expect(cleanLabel('VIREMENT INSTANTANE VIR INST M MEHDI FERCHICHI'), 'M Mehdi Ferchichi');
    expect(cleanLabel('CB PAIEMENT A FERCHICHIMEHDI'), 'Ferchichimehdi');
    expect(cleanLabel('0918915 CB HACAPURI 18/10'), 'Hacapuri');
    expect(cleanLabel('0918915 Cb Ls Frites Atelie 17/10'), 'Ls Frites Atelie');
    expect(cleanLabel('CB AMAZON PAYMENTS 19/10/26 CBLM MEHDI F'), 'Amazon Payments');
    expect(cleanLabel('Scalapay 16/10/26 Cblm Mehdi'), 'Scalapay');
    expect(cleanLabel('Bienvenue Coffe 17/10/26 Lille'), 'Bienvenue Coffe');
    expect(cleanLabel('7/11 SHOP'), '7/11 Shop');
  });

  test('même opération, libellés différents', () {
    expect(sameLabelRoot('Amazon Payments', 'Amazon Payments 19/10/26 Cblm Meh'), isTrue);
    expect(sameLabelRoot('Antwerp Koffie 3', 'Antwerp Koffie 3 18/10/26 Antwerpen'), isTrue);
    expect(sameLabelRoot('Scalapay', 'Amazon Payments'), isFalse);
  });

  test('date de paiement lue dans le libellé', () {
    final booked = DateTime(2026, 10, 20);
    expect(operationDateIn('CB ANTWERP KOFFIE 3 18/10/26 ANTWERPEN', booked), DateTime(2026, 10, 18));
    expect(operationDateIn('0918915 CB HACAPURI 18/10', booked), DateTime(2026, 10, 18));
    expect(operationDateIn('CB KFC 30/12', DateTime(2027, 1, 2)), DateTime(2026, 12, 30));
    expect(operationDateIn('VIR SALAIRE', booked), isNull);
    expect(operationDateIn('7/11 SHOP', booked), isNull); // pas une date de paiement plausible
  });

  test('mot-clé marchand', () {
    expect(merchantKey('CB CARREFOUR MARKET 21/10'), 'CARREFOUR MARKET');
    expect(merchantKey('Netflix.com'), 'NETFLIX.COM');
  });

  test('normalisation', () {
    expect(normalize('Prélèvement  Santé'), 'PRELEVEMENT SANTE');
  });
}
