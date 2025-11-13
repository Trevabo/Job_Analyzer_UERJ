#!/usr/bin/env ruby

require 'open-uri'
require 'nokogiri'
require 'sqlite3'

# --- CONFIGURAÇÃO ---
# URL base para as ementas da UERJ
URL_BASE_UERJ = "https://www.ementario.uerj.br/ementa.php?cdg_disciplina="
# Nome do arquivo do banco de dados
DB_FILE = "ementas_uerj.db"

# --- MÓDULO DE BANCO DE DADOS ---

# Função para configurar o banco de dados e criar a tabela de disciplinas.
def setup_database(db_file)
  db = SQLite3::Database.new(db_file)
  db.execute <<-SQL
    CREATE TABLE IF NOT EXISTS disciplinas (
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      codigo_disciplina TEXT NOT NULL UNIQUE,
      nome_disciplina TEXT,
      tipo_aula TEXT,
      ementa TEXT,
      objetivos TEXT,
      bibliografia TEXT
    );
  SQL
  puts "Banco de dados '#{db_file}' pronto para uso."
  db
end

# Função para inserir ou atualizar os dados de uma disciplina no banco de dados.
def salvar_disciplina(db, dados)
  # Verifica se já existe um registro com o mesmo código
  existing_record = db.get_first_value("SELECT COUNT(*) FROM disciplinas WHERE codigo_disciplina = ?", dados[:codigo])

  if existing_record > 0
    puts "Dados para o código #{dados[:codigo]} já existem no banco. Pulando inserção."
    return
  end
  
  # Se não existir, insere um novo registro
  db.execute("INSERT INTO disciplinas (codigo_disciplina, nome_disciplina, tipo_aula, ementa, objetivos, bibliografia)
              VALUES (?, ?, ?, ?, ?, ?)",
              [
                dados[:codigo],
                dados[:nome_disciplina],
                dados[:tipo_aula],
                dados[:ementa],
                dados[:objetivos],
                dados[:bibliografia]
              ])
  puts "Disciplina '#{dados[:nome_disciplina]}' (código: #{dados[:codigo]}) salva com sucesso!"
end

# --- MÓDULO DE WEB SCRAPING (VERSÃO CORRIGIDA E ROBUSTA) ---

def extrair_dados_disciplina(codigo)
  url = "#{URL_BASE_UERJ}#{codigo}"
  puts "\nBuscando dados em: #{url}"
  dados = { codigo: codigo }

  begin
    html = URI.open(url).read
    doc = Nokogiri::HTML(html)

    # Checa se a disciplina existe antes de continuar.
    if doc.text.include?('DISCIPLINA INEXISTENTE')
      puts "AVISO: Disciplina com código #{codigo} não encontrada no ementário."
      return nil
    end

    # 1. Extrair o nome da disciplina
    # Seleciona o <span> que vem depois do <b> que contém "DISCIPLINA:"
    disciplina_tag = doc.at('b:contains("DISCIPLINA:")')
    dados[:nome_disciplina] = disciplina_tag ? disciplina_tag.next_element.text.strip : "Não encontrado"

    # 2. Extrair os tipos de aula
    tipos_de_aula = []
    tabela_aulas_header = doc.at('b:contains("TIPO DE AULA")')
    if tabela_aulas_header
      tabela_aulas = tabela_aulas_header.ancestors('table').first
      if tabela_aulas
        tabela_aulas.css('tr').drop(1).each do |linha|
          tipo = linha.at('td')&.text&.strip&.gsub('<br>', '/')
          tipos_de_aula << tipo if tipo && !tipo.empty?
        end
      end
    end
    dados[:tipo_aula] = tipos_de_aula.empty? ? "Não encontrado" : tipos_de_aula.join(', ')

    # 3. Extrair Ementa, Objetivos e Bibliografia (usando seletores diretos e robustos)
    # A lógica 'b ~ span' significa: "Encontre o <span> que é irmão e vem depois do <b>"
    ementa_span = doc.at('b:contains("EMENTA:") ~ span')
    dados[:ementa] = ementa_span ? ementa_span.text.strip : "Não encontrada"

    objetivos_span = doc.at('b:contains("OBJETIVO(S):") ~ span')
    dados[:objetivos] = objetivos_span ? objetivos_span.text.strip : "Não encontrados"

    bibliografia_span = doc.at('b:contains("BIBLIOGRAFIA:") ~ span')
    dados[:bibliografia] = bibliografia_span ? bibliografia_span.inner_html.gsub(/<br\s*\/?>/, "\n").strip : "Não encontrada"

    return dados

  rescue OpenURI::HTTPError => e
    puts "Erro ao buscar a disciplina com código #{codigo}: #{e.message}. Verifique se o código está correto."
    return nil
  rescue => e
    puts "Ocorreu um erro inesperado ao processar o código #{codigo}: #{e.message}"
    return nil
  end
end

# --- ORQUESTRAÇÃO E INTERFACE DE LINHA DE COMANDO (CLI) ---

def main
  puts "--- Web Scraper de Ementas da UERJ ---"
  db = setup_database(DB_FILE)

  loop do
    puts "\nDigite os códigos das disciplinas separados por vírgula ou espaço (ou 'sair' para terminar):"
    print "> "
    entrada = gets.chomp

    break if entrada.downcase == 'sair'
    
    # Limpa a entrada do usuário e separa os códigos em um array
    codigos = entrada.split(/[\s,]+/).reject(&:empty?)

    if codigos.empty?
      puts "Nenhum código válido foi inserido. Tente novamente."
      next
    end

    codigos.each do |codigo|
      # Garante que o código contenha apenas números
      if codigo.match?(/^\d+$/)
        dados_disciplina = extrair_dados_disciplina(codigo)
        salvar_disciplina(db, dados_disciplina) if dados_disciplina
      else
        puts "Código '#{codigo}' inválido. Por favor, insira apenas números."
      end
    end
  end

  puts "\nProcesso finalizado."
  db.close
end

# Inicia a execução do script
if __FILE__ == $0
  main
end