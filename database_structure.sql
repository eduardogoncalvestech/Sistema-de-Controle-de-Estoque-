-- =============================================================================
-- ARQUIVO DE ESTRUTURA DO BANCO DE DADOS: GESTÃO DE ESTOQUE INTELIGENTE
-- SGBD: PostgreSQL
-- AUTOR: Gemini Code Assist (como Engenheiro de Dados)
-- DATA DE CRIAÇÃO: 2023-10-27
-- DESCRIÇÃO: Define a estrutura de tabelas, views e triggers para o sistema.
-- =============================================================================

-- Habilita a extensão para UUIDs, garantindo chaves primárias únicas e não sequenciais.
CREATE EXTENSION IF NOT EXISTS "uuid-ossp";

-- =============================================================================
-- CRIAÇÃO DAS TABELAS
-- =============================================================================

-- Tabela de Categorias de Produtos
-- Armazena as diferentes categorias para organização dos produtos.
CREATE TABLE IF NOT EXISTS public.categorias (
    id_categoria SERIAL PRIMARY KEY,
    nome VARCHAR(100) NOT NULL UNIQUE,
    descricao TEXT,
    data_criacao TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    ativo BOOLEAN NOT NULL DEFAULT TRUE
);

COMMENT ON TABLE public.categorias IS 'Tabela para categorização de produtos.';
COMMENT ON COLUMN public.categorias.nome IS 'Nome único da categoria (ex: Hardware, Periféricos).';

-- Tabela de Fornecedores
-- Armazena informações detalhadas sobre os fornecedores dos produtos.
CREATE TABLE IF NOT EXISTS public.fornecedores (
    id_fornecedor SERIAL PRIMARY KEY,
    nome_fantasia VARCHAR(150) NOT NULL,
    razao_social VARCHAR(150) NOT NULL UNIQUE,
    cnpj VARCHAR(18) NOT NULL UNIQUE, -- Formato: XX.XXX.XXX/XXXX-XX
    contato_email VARCHAR(100),
    contato_telefone VARCHAR(20),
    endereco TEXT,
    data_cadastro TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

COMMENT ON TABLE public.fornecedores IS 'Tabela para cadastro de fornecedores.';
COMMENT ON COLUMN public.fornecedores.cnpj IS 'CNPJ único do fornecedor, serve como identificador legal.';

-- Tabela de Produtos
-- Tabela central do sistema, armazena os detalhes de cada item em estoque.
CREATE TABLE IF NOT EXISTS public.produtos (
    id_produto UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    sku VARCHAR(50) NOT NULL UNIQUE, -- Stock Keeping Unit
    nome VARCHAR(200) NOT NULL,
    descricao TEXT,
    id_categoria INT NOT NULL,
    id_fornecedor INT,
    preco_custo NUMERIC(10, 2) NOT NULL CHECK (preco_custo >= 0),
    preco_venda NUMERIC(10, 2) NOT NULL CHECK (preco_venda >= 0),
    saldo_atual INT NOT NULL DEFAULT 0 CHECK (saldo_atual >= 0),
    nivel_minimo_estoque INT NOT NULL DEFAULT 0 CHECK (nivel_minimo_estoque >= 0),
    unidade_medida VARCHAR(20) NOT NULL DEFAULT 'unidade',
    data_criacao TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    data_atualizacao TIMESTAMPTZ,
    
    CONSTRAINT fk_categoria FOREIGN KEY (id_categoria) REFERENCES public.categorias(id_categoria),
    CONSTRAINT fk_fornecedor FOREIGN KEY (id_fornecedor) REFERENCES public.fornecedores(id_fornecedor)
);

CREATE INDEX IF NOT EXISTS idx_produtos_nome ON public.produtos (nome);
COMMENT ON TABLE public.produtos IS 'Tabela principal que armazena os itens de estoque.';
COMMENT ON COLUMN public.produtos.sku IS 'Código único de identificação do produto no estoque.';
COMMENT ON COLUMN public.produtos.saldo_atual IS 'Quantidade atual do produto em estoque. Atualizado via trigger.';

-- Tabela de Movimentação de Estoque
-- Registra todas as entradas e saídas de produtos, criando um histórico auditável.
CREATE TABLE IF NOT EXISTS public.movimentacao_estoque (
    id_movimentacao BIGSERIAL PRIMARY KEY,
    id_produto UUID NOT NULL,
    tipo_movimentacao VARCHAR(10) NOT NULL CHECK (tipo_movimentacao IN ('ENTRADA', 'SAIDA')),
    quantidade INT NOT NULL CHECK (quantidade > 0),
    data_movimentacao TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    id_usuario_responsavel UUID, -- Referência a uma futura tabela de usuários
    observacao TEXT,
    
    CONSTRAINT fk_produto_movimentacao FOREIGN KEY (id_produto) REFERENCES public.produtos(id_produto) ON DELETE RESTRICT
);

CREATE INDEX IF NOT EXISTS idx_movimentacao_produto_data ON public.movimentacao_estoque (id_produto, data_movimentacao DESC);
COMMENT ON TABLE public.movimentacao_estoque IS 'Log de todas as entradas e saídas de produtos.';
COMMENT ON COLUMN public.movimentacao_estoque.tipo_movimentacao IS 'Define se a movimentação é de ENTRADA ou SAIDA.';

-- =============================================================================
-- CRIAÇÃO DE TRIGGERS E FUNÇÕES
-- =============================================================================

-- Função para atualizar o saldo do produto
CREATE OR REPLACE FUNCTION fn_atualiza_saldo_produto()
RETURNS TRIGGER AS $$
BEGIN
    -- Atualiza a data de modificação do produto
    UPDATE public.produtos
    SET data_atualizacao = NOW()
    WHERE id_produto = NEW.id_produto;

    IF NEW.tipo_movimentacao = 'ENTRADA' THEN
        UPDATE public.produtos
        SET saldo_atual = saldo_atual + NEW.quantidade
        WHERE id_produto = NEW.id_produto;
    ELSIF NEW.tipo_movimentacao = 'SAIDA' THEN
        UPDATE public.produtos
        SET saldo_atual = saldo_atual - NEW.quantidade
        WHERE id_produto = NEW.id_produto;
    END IF;
    
    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

-- Trigger que aciona a função após a inserção na tabela de movimentação
CREATE TRIGGER trg_atualiza_saldo_produto
AFTER INSERT ON public.movimentacao_estoque
FOR EACH ROW
EXECUTE FUNCTION fn_atualiza_saldo_produto();

COMMENT ON TRIGGER trg_atualiza_saldo_produto ON public.movimentacao_estoque IS 'Atualiza o saldo na tabela de produtos automaticamente após cada movimentação.';

-- =============================================================================
-- CRIAÇÃO DE VIEWS PARA RELATÓRIOS
-- =============================================================================

-- View: Relatório de Estoque Baixo
-- Identifica rapidamente produtos que estão abaixo do nível mínimo de estoque.
CREATE OR REPLACE VIEW public.vw_relatorio_estoque_baixo AS
SELECT
    p.sku,
    p.nome,
    c.nome AS categoria,
    p.saldo_atual,
    p.nivel_minimo_estoque,
    (p.nivel_minimo_estoque - p.saldo_atual) AS necessidade_reposicao,
    f.nome_fantasia AS fornecedor,
    f.contato_email
FROM
    public.produtos p
JOIN
    public.categorias c ON p.id_categoria = c.id_categoria
LEFT JOIN
    public.fornecedores f ON p.id_fornecedor = f.id_fornecedor
WHERE
    p.saldo_atual < p.nivel_minimo_estoque
ORDER BY
    necessidade_reposicao DESC;

COMMENT ON VIEW public.vw_relatorio_estoque_baixo IS 'View para consulta rápida de produtos com estoque abaixo do mínimo definido.';

-- View: Relatório de Valor Total do Estoque
-- Calcula o valor total do estoque, tanto por produto quanto o valor geral.
CREATE OR REPLACE VIEW public.vw_relatorio_valor_estoque AS
SELECT
    p.sku,
    p.nome,
    p.saldo_atual,
    p.preco_custo,
    (p.saldo_atual * p.preco_custo) AS valor_total_produto,
    c.nome AS categoria
FROM
    public.produtos p
JOIN
    public.categorias c ON p.id_categoria = c.id_categoria
WHERE
    p.saldo_atual > 0
ORDER BY
    valor_total_produto DESC;

COMMENT ON VIEW public.vw_relatorio_valor_estoque IS 'View que calcula o valor de custo total para cada produto em estoque.';

-- =============================================================================
-- INSERÇÃO DE DADOS DE EXEMPLO (DENSE DATA)
-- =============================================================================

-- Inserindo Categorias
INSERT INTO public.categorias (nome, descricao) VALUES
('Hardware', 'Componentes físicos de computadores e servidores.'),
('Periféricos', 'Dispositivos de entrada/saída, como mouses, teclados e monitores.'),
('Software', 'Licenças de sistemas operacionais, suítes de escritório e outros.'),
('Redes', 'Roteadores, switches, cabos e outros equipamentos de rede.'),
('Acessórios', 'Cabos, adaptadores, suportes e outros itens complementares.');

-- Inserindo Fornecedores
INSERT INTO public.fornecedores (nome_fantasia, razao_social, cnpj, contato_email, endereco) VALUES
('PC Peças', 'PC Peças e Componentes LTDA', '11.222.333/0001-44', 'vendas@pcpecas.com', 'Rua dos Componentes, 123, São Paulo, SP'),
('Global Tech', 'Global Technology Solutions S.A.', '55.666.777/0001-88', 'contato@globaltech.com', 'Av. das Nações, 999, Rio de Janeiro, RJ'),
('Importa Fácil', 'Importa Fácil Comércio Exterior LTDA', '99.888.777/0001-22', 'comercial@importafacil.net', 'Porto de Santos, Armazém 4, Santos, SP');

-- Inserindo Produtos (com UUIDs fixos para consistência nas movimentações)
INSERT INTO public.produtos (id_produto, sku, nome, id_categoria, id_fornecedor, preco_custo, preco_venda, saldo_atual, nivel_minimo_estoque) VALUES
('a1b2c3d4-e5f6-7890-1234-567890abcdef', 'HDW-001', 'Processador Core i7 13th Gen', 1, 1, 1800.50, 2599.90, 50, 10),
('b2c3d4e5-f6a7-8901-2345-67890abcdef1', 'HDW-002', 'Placa de Vídeo RTX 4070 Ti', 1, 2, 4500.00, 6200.00, 20, 5),
('c3d4e5f6-a7b8-9012-3456-7890abcdef12', 'PER-001', 'Mouse Gamer Sem Fio G Pro', 2, 1, 450.75, 799.00, 100, 30),
('d4e5f6a7-b8c9-0123-4567-890abcdef123', 'PER-002', 'Teclado Mecânico K95', 2, 3, 890.00, 1350.00, 40, 15),
('e5f6a7b8-c9d0-1234-5678-90abcdef1234', 'SFT-001', 'Licença Windows Server 2022', 3, 2, 2500.00, 3500.00, 200, 50),
('f6a7b8c9-d0e1-2345-6789-0abcdef12345', 'RED-001', 'Switch Gerenciável 24 Portas', 4, 2, 1200.00, 1999.90, 30, 10),
('a7b8c9d0-e1f2-3456-7890-bcdef1234567', 'ACS-001', 'Cabo HDMI 2.1 8K (3m)', 5, 3, 80.50, 149.90, 500, 100);

-- Inserindo Movimentações de Estoque (simulando histórico)
-- Note que o saldo na tabela de produtos já foi definido, estas inserções acionariam o trigger em um ambiente real.
-- Para fins de demonstração, o saldo inicial já está correto.
-- Exemplo de como seriam as inserções que geraram o saldo atual:
-- INSERT INTO public.movimentacao_estoque (id_produto, tipo_movimentacao, quantidade, observacao) VALUES ('a1b2c3d4-e5f6-7890-1234-567890abcdef', 'ENTRADA', 60, 'Pedido de compra #1024');
-- INSERT INTO public.movimentacao_estoque (id_produto, tipo_movimentacao, quantidade, observacao) VALUES ('a1b2c3d4-e5f6-7890-1234-567890abcdef', 'SAIDA', 10, 'Venda #512');

-- =============================================================================
-- FIM DO SCRIPT
-- =============================================================================
