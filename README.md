# Simulador de Gestão de Estoque Inteligente

Este projeto é uma simulação de um sistema de gestão de estoque (Inventory Management System - IMS) desenvolvido para demonstrar conceitos avançados de banco de dados e uma interface de usuário reativa. O sistema permite o monitoramento de produtos, controle de movimentações e geração de relatórios estratégicos.

**Ambiente de Desenvolvimento:** Desenvolvido e testado em ambiente **Debian 12 (Bookworm)**.

## Visão Geral

O projeto consiste em:
1.  **Interface de Simulação (`index.html`):** Uma aplicação web single-page com tema dark e detalhes em verde neon, que simula a interação com o backend e o banco de dados.
2.  **Arquitetura de Banco de Dados (`database_structure.sql`):** Um script SQL robusto (PostgreSQL) que define a estrutura de dados, incluindo tabelas, views e triggers, seguindo as melhores práticas de modelagem.

## Arquitetura e Design do Banco de Dados

A espinha dorsal deste projeto é sua arquitetura de banco de dados, projetada para performance, integridade e escalabilidade.

### Otimização de Consultas com Views

Para acelerar a geração de relatórios e simplificar as consultas do lado da aplicação, foram implementadas `Views`:

-   `vw_relatorio_estoque_baixo`: Pré-processa e une dados das tabelas `produtos`, `categorias` e `fornecedores` para criar um relatório instantâneo dos itens que necessitam de reposição. Isso evita que a aplicação execute `JOINs` complexos repetidamente, otimizando o tempo de resposta para uma das consultas mais críticas do sistema.
-   `vw_relatorio_valor_estoque`: Calcula o valor de custo total para cada produto em estoque. Essa view permite análises financeiras rápidas sobre o capital imobilizado em estoque, sem a necessidade de cálculos em tempo real na aplicação.

### Normalização e Integridade dos Dados

A estrutura do banco de dados foi projetada utilizando a **Terceira Forma Normal (3NF)** para garantir a eliminação de redundância e aprimorar a integridade dos dados:

-   **Separação de Entidades:** `Produtos`, `Categorias` e `Fornecedores` são mantidos em tabelas distintas. Isso significa que a alteração do nome de um fornecedor, por exemplo, é feita em um único local (`fornecedores`), e essa alteração é refletida automaticamente em todos os produtos associados, evitando inconsistências.
-   **Chaves Estrangeiras (`FOREIGN KEY`):** O uso rigoroso de chaves estrangeiras garante que um produto não possa ser associado a uma categoria ou fornecedor que não exista, mantendo a consistência relacional.
-   **Automação com Triggers:** A `trigger` `trg_atualiza_saldo_produto` é um pilar da integridade de dados do sistema. Ela é acionada automaticamente sempre que uma nova movimentação é registrada na tabela `movimentacao_estoque`. A função `fn_atualiza_saldo_produto` recalcula o `saldo_atual` na tabela `produtos`, garantindo que o saldo seja **sempre preciso e consistente**, eliminando a possibilidade de erro humano ou falha de lógica na aplicação.

## Como o Projeto Resolve Problemas Reais de Logística

Este modelo de sistema ataca diretamente os desafios diários da gestão de estoque:

1.  **Prevenção de Ruptura de Estoque (Stockout):** O relatório de estoque baixo (`vw_relatorio_estoque_baixo`) permite que os gestores identifiquem proativamente os produtos que estão prestes a acabar, acionando o processo de compra antes que a falta do item impacte as vendas.

2.  **Redução de Erros Operacionais:** Ao automatizar o cálculo do saldo de estoque via `triggers`, o sistema elimina a necessidade de atualizações manuais, que são uma fonte comum de erros. Isso garante uma visão precisa e em tempo real do inventário.

3.  **Visibilidade e Tomada de Decisão:** A interface centralizada e os relatórios claros fornecem uma visão completa do estado do estoque. A view `vw_relatorio_valor_estoque` ajuda os gestores a entender o valor financeiro do seu inventário, auxiliando em decisões estratégicas sobre compras, promoções e liquidação de estoque.

4.  **Auditabilidade:** A tabela `movimentacao_estoque` funciona como um livro-razão imutável (em termos de lógica de negócio), registrando cada entrada e saída. Isso é crucial para auditorias, investigações de discrepâncias e análise de tendências de movimentação de produtos.
