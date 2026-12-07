import Testing
import Foundation
@testable import SoftSpend

/// Base da divisão da viagem com amigos (`Services/AcertoViagem.swift`): a
/// partilha em centavos (`dividirIgual`), o que cada um tem a pagar ou a
/// receber (`saldos`) e as transferências que zeram a conta (`acerto`).
struct AcertoViagemTests {

    // MARK: dividirIgual

    /// 100,00 em 3 partes não fecha em centavos: o 1 centavo de resto vai
    /// para o primeiro da ordem recebida — 33,34 / 33,33 / 33,33.
    @Test func cemReaisEntreTres() {
        let partes = AcertoViagem.dividirIgual(100, entre: ["A", "B", "C"])
        #expect(partes == [
            "A": Decimal(string: "33.34")!,
            "B": Decimal(string: "33.33")!,
            "C": Decimal(string: "33.33")!,
        ])
        #expect(partes.values.reduce(0, +) == 100)
    }

    /// Resto é o valor todo: 1 centavo entre dois fica com o primeiro e o
    /// segundo recebe 0,00 — a soma continua exata.
    @Test func umCentavoEntreDois() {
        #expect(AcertoViagem.dividirIgual(Decimal(string: "0.01")!, entre: ["A", "B"]) == [
            "A": Decimal(string: "0.01")!,
            "B": Decimal(string: "0.00")!,
        ])
    }

    /// O resto vai para os primeiros **na ordem recebida**, não na ordem do
    /// id: com ["C", "A", "B"] os centavos a mais são de C e de A.
    @Test func restoVaiParaOsPrimeirosNaOrdemRecebida() {
        #expect(AcertoViagem.dividirIgual(Decimal(string: "0.05")!, entre: ["C", "A", "B"]) == [
            "C": Decimal(string: "0.02")!,
            "A": Decimal(string: "0.02")!,
            "B": Decimal(string: "0.01")!,
        ])
    }

    /// Sem ninguém para dividir, não há partes. Id repetido conta uma vez —
    /// o dicionário não comportaria duas partes para o mesmo id.
    @Test func idsVaziosOuRepetidos() {
        #expect(AcertoViagem.dividirIgual(50, entre: []) == [:])
        #expect(AcertoViagem.dividirIgual(10, entre: ["A", "A", "B"]) == ["A": 5, "B": 5])
    }

    /// Valor negativo também fecha: -100 ÷ 3 = -33,34 / -33,33 / -33,33 (o
    /// centavo a mais é do primeiro, agora para baixo).
    @Test func valorNegativoDivideEFecha() {
        let partes = AcertoViagem.dividirIgual(-100, entre: ["A", "B", "C"])
        #expect(partes == [
            "A": Decimal(string: "-33.34")!,
            "B": Decimal(string: "-33.33")!,
            "C": Decimal(string: "-33.33")!,
        ])
        #expect(partes.values.reduce(0, +) == -100)
    }

    // MARK: saldos

    /// A paga 90 dividido entre os três: o saldo é o que pagou menos a parte
    /// dele — A +60 (tem a receber), B −30 e C −30 (têm a pagar).
    @Test func saldoEhOPagoMenosAParte() throws {
        let gasto = AcertoViagem.GastoDividido(
            valor: 90, pagoPor: "A",
            partes: AcertoViagem.dividirIgual(90, entre: ["A", "B", "C"])
        )
        #expect(try AcertoViagem.saldos([gasto]) == ["A": 60, "B": -30, "C": -30])
    }

    /// Quatro pessoas e cinco gastos misturados (iguais e só entre alguns):
    /// a soma dos saldos zera, porque tudo que entra por `pagoPor` sai pelas
    /// `partes`.
    @Test func saldosDeVariosGastosSomamZero() throws {
        let todos = ["ana", "bia", "caio", "duda"]
        let gastos = [
            AcertoViagem.GastoDividido(valor: 40, pagoPor: "ana",
                partes: AcertoViagem.dividirIgual(40, entre: todos)),
            AcertoViagem.GastoDividido(valor: 30, pagoPor: "bia",
                partes: AcertoViagem.dividirIgual(30, entre: ["ana", "bia", "caio"])),
            AcertoViagem.GastoDividido(valor: 21, pagoPor: "caio",
                partes: AcertoViagem.dividirIgual(21, entre: ["ana", "caio", "duda"])),
            AcertoViagem.GastoDividido(valor: 12, pagoPor: "duda",
                partes: AcertoViagem.dividirIgual(12, entre: ["bia", "duda"])),
            AcertoViagem.GastoDividido(valor: 9, pagoPor: "ana",
                partes: AcertoViagem.dividirIgual(9, entre: todos)),
        ]
        let saldos = try AcertoViagem.saldos(gastos)
        #expect(saldos == [
            "ana": Decimal(string: "19.75")!,
            "bia": Decimal(string: "1.75")!,
            "caio": Decimal(string: "-8.25")!,
            "duda": Decimal(string: "-13.25")!,
        ])
        #expect(saldos.values.reduce(0, +) == 0)
    }

    /// Gasto cujas partes não somam o valor é recusado — 30 + 30 não é 90.
    @Test func partesQueNaoSomamOValorLancamErro() {
        let furado = AcertoViagem.GastoDividido(
            valor: 90, pagoPor: "A", partes: ["A": 30, "B": 30])
        #expect(throws: ErroAcerto.partesNaoSomamValor) {
            _ = try AcertoViagem.saldos([furado])
        }
    }

    // MARK: acerto

    /// Saldos A +60, B −30, C −30: o maior credor recebe dos dois devedores —
    /// B antes de C (empate de dívida desfeito pela ordem do id).
    @Test func acertoDaViagemDeTres() {
        #expect(AcertoViagem.acerto(["A": 60, "B": -30, "C": -30]) == [
            .init(de: "B", para: "A", valor: 30),
            .init(de: "C", para: "A", valor: 30),
        ])
    }

    /// Com 4 pessoas e dívidas e créditos desencontrados saem 3
    /// transferências (nunca mais que n−1) e ninguém paga a si mesmo.
    @Test func acertoDeQuatroPessoas() {
        let saldos: [String: Decimal] = [
            "ana": Decimal(string: "19.75")!,
            "bia": Decimal(string: "1.75")!,
            "caio": Decimal(string: "-8.25")!,
            "duda": Decimal(string: "-13.25")!,
        ]
        let transferencias = AcertoViagem.acerto(saldos)
        #expect(transferencias == [
            .init(de: "duda", para: "ana", valor: Decimal(string: "13.25")!),
            .init(de: "caio", para: "ana", valor: Decimal(string: "6.50")!),
            .init(de: "caio", para: "bia", valor: Decimal(string: "1.75")!),
        ])
        #expect(transferencias.count <= saldos.count - 1)
        #expect(transferencias.allSatisfy { $0.de != $0.para })
    }

    /// O acerto é determinístico: a ordem interna do dicionário (outra em
    /// cada execução) não muda a lista — empates caem na ordem do id.
    @Test func acertoDaMesmaListaEmQualquerOrdemDoDicionario() {
        let um: [String: Decimal] = ["C": -30, "A": 60, "B": -30]
        let outro: [String: Decimal] = ["B": -30, "C": -30, "A": 60]
        let esperado: [AcertoViagem.Transferencia] = [
            .init(de: "B", para: "A", valor: 30),
            .init(de: "C", para: "A", valor: 30),
        ]
        #expect(AcertoViagem.acerto(um) == esperado)
        #expect(AcertoViagem.acerto(outro) == esperado)
        #expect(AcertoViagem.acerto(um) == AcertoViagem.acerto(um))
    }

    /// Sem dívida não há transferência — saldo zerado não entra na conta.
    @Test func acertoSemDividaDevolveVazio() {
        #expect(AcertoViagem.acerto([:]) == [])
        #expect(AcertoViagem.acerto(["A": 0, "B": 0]) == [])
    }
}
