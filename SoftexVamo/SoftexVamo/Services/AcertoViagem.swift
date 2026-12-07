//
//  AcertoViagem.swift
//  SoftSpend
//

import Foundation

/// Erro do cálculo de acerto da viagem.
nonisolated enum ErroAcerto: Error, Equatable {
    /// As `partes` do gasto não somam o `valor` — fechar a conta com elas
    /// dividiria errado, então `saldos` recusa em vez de seguir.
    case partesNaoSomamValor
}

/// Divisão dos gastos da viagem entre amigos: quem pagou o quê, quanto cada
/// um consumiu e as transferências que zeram a conta. Só cálculo, sem
/// SwiftData nem tela — e sempre em `Decimal` (nunca `Double`, que acumularia
/// erro de arredondamento na conta).
nonisolated enum AcertoViagem {

    /// Um gasto pago por `pagoPor` e já dividido: `partes` é quanto cada id
    /// consumiu e deve somar `valor` (monte-as com `dividirIgual` ou com a
    /// divisão manual da tela).
    struct GastoDividido: Equatable, Sendable {
        var valor: Decimal
        var pagoPor: String
        var partes: [String: Decimal]
    }

    /// Pagamento que acerta parte da conta: `de` entrega `valor` para `para`.
    struct Transferencia: Equatable, Sendable {
        var de: String
        var para: String
        var valor: Decimal
    }

    /// Divide `valor` em partes iguais de centavo entre `ids`. Quando o valor
    /// não fecha (100 ÷ 3), o resto vira 1 centavo a mais para cada um dos
    /// primeiros na ordem recebida — a soma das partes é sempre exatamente
    /// `valor` (arredondado a centavos antes de dividir).
    /// `ids` vazio devolve `[:]`; id repetido conta uma vez só — o dicionário
    /// não comportaria duas partes para o mesmo id.
    static func dividirIgual(_ valor: Decimal, entre ids: [String]) -> [String: Decimal] {
        var vistos = Set<String>()
        let unicos = ids.filter { vistos.insert($0).inserted }
        guard !unicos.isEmpty else { return [:] }

        let total = centavos(de: valor)
        let base = total / unicos.count
        var resto = total - base * unicos.count   // mesmo sinal de `total`

        var partes: [String: Decimal] = [:]
        partes.reserveCapacity(unicos.count)
        for id in unicos {
            var parte = base
            if resto != 0 {
                let ajuste = resto > 0 ? 1 : -1
                parte += ajuste
                resto -= ajuste
            }
            partes[id] = Decimal(parte) / 100
        }
        return partes
    }

    /// Quanto cada id tem a receber (positivo) ou a pagar (negativo): o que
    /// pagou menos as partes dele em cada gasto. Lança
    /// `ErroAcerto.partesNaoSomamValor` quando as `partes` de um gasto não
    /// somam o `valor` dele — fechar a conta assim dividiria errado.
    static func saldos(_ gastos: [GastoDividido]) throws -> [String: Decimal] {
        var saldos: [String: Decimal] = [:]
        for gasto in gastos {
            let soma = gasto.partes.values.reduce(0, +)
            guard soma == gasto.valor else { throw ErroAcerto.partesNaoSomamValor }
            saldos[gasto.pagoPor, default: 0] += gasto.valor
            for (id, parte) in gasto.partes {
                saldos[id, default: 0] -= parte
            }
        }
        return saldos
    }

    /// As transferências que zeram os `saldos`: a cada passo o maior devedor
    /// paga ao maior credor, até não sobrar dívida. Empate é desfeito pela
    /// ordem do id, então o mesmo cálculo gera sempre a mesma lista — não
    /// importa a ordem interna do dicionário. Ninguém paga a si mesmo (cada
    /// id tem um saldo só) e saem no máximo n−1 transferências.
    static func acerto(_ saldos: [String: Decimal]) -> [Transferencia] {
        // Maior dívida/crédito primeiro; em empate, id menor primeiro.
        let porMaiorValorDepoisId = { (a: (String, Decimal), b: (String, Decimal)) in
            a.1 != b.1 ? a.1 > b.1 : a.0 < b.0
        }
        var devedores = saldos.filter { $0.value < 0 }
            .map { ($0.key, -$0.value) }
            .sorted(by: porMaiorValorDepoisId)
        var credores = saldos.filter { $0.value > 0 }
            .map { ($0.key, $0.value) }
            .sorted(by: porMaiorValorDepoisId)

        var lista: [Transferencia] = []
        var i = 0, j = 0
        while i < devedores.count, j < credores.count {
            let valor = min(devedores[i].1, credores[j].1)
            lista.append(Transferencia(de: devedores[i].0, para: credores[j].0, valor: valor))
            devedores[i].1 -= valor
            credores[j].1 -= valor
            if devedores[i].1 == 0 { i += 1 }
            if credores[j].1 == 0 { j += 1 }
        }
        return lista
    }

    /// `valor` em centavos inteiros, arredondado (meio centavo para longe de
    /// zero) — a divisão se dá em centavos, sem fração.
    private static func centavos(de valor: Decimal) -> Int {
        var vezes100 = valor * 100
        var arredondado = Decimal()
        NSDecimalRound(&arredondado, &vezes100, 0, .plain)
        return NSDecimalNumber(decimal: arredondado).intValue
    }
}
