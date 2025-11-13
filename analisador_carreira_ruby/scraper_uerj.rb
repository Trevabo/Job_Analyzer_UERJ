# scraper_uerj.rb
require 'sqlite3'
require 'nokogiri'
require 'open-uri'

DB_FILE = 'ementas_uerj.db'

# =====================================================
# CONFIGURAÇÕES DE BANCO
# =====================================================
def setup_database(db_file = DB_FILE)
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
  db
end

def salvar_disciplina(db, dados)
  return if dados.nil?
  existe = db.get_first_value("SELECT COUNT(*) FROM disciplinas WHERE codigo_disciplina = ?", dados[:codigo])
  if existe > 0
    puts "⚠️  Disciplina #{dados[:codigo]} já existe, pulando..."
    return
  end

  db.execute("INSERT INTO disciplinas (codigo_disciplina, nome_disciplina, tipo_aula, ementa, objetivos, bibliografia)
              VALUES (?, ?, ?, ?, ?, ?)",
              [dados[:codigo], dados[:nome_disciplina], dados[:tipo_aula],
               dados[:ementa], dados[:objetivos], dados[:bibliografia]])
  puts "✅ Disciplina '#{dados[:nome_disciplina]}' (#{dados[:codigo]}) salva!"
end

# =====================================================
# SCRAPER DO EMENTÁRIO UERJ
# =====================================================
def extrair_dados_disciplina(codigo)
  url = "https://www.ementario.uerj.br/ementa.php?cdg_disciplina=#{codigo}"
  puts "\nBuscando dados em: #{url}"
  dados = { codigo: codigo }

  begin
    html = URI.open(url).read
    doc = Nokogiri::HTML(html)
    return nil if doc.text.include?('DISCIPLINA INEXISTENTE')

    dados[:nome_disciplina] = doc.at('b:contains("DISCIPLINA:")')&.next_element&.text&.strip || "Não encontrado"

    tipos = []
    tabela = doc.at('b:contains("TIPO DE AULA")')&.ancestors('table')&.first
    if tabela
      tabela.css('tr').drop(1).each do |linha|
        tipo = linha.at('td')&.text&.strip
        tipos << tipo if tipo && !tipo.empty?
      end
    end
    dados[:tipo_aula] = tipos.empty? ? "Não encontrado" : tipos.join(', ')

    dados[:ementa] = doc.at('b:contains("EMENTA:") ~ span')&.text&.strip || "Não encontrada"
    dados[:objetivos] = doc.at('b:contains("OBJETIVO(S):") ~ span')&.text&.strip || "Não encontrados"
    dados[:bibliografia] = doc.at('b:contains("BIBLIOGRAFIA:") ~ span')&.inner_html&.gsub(/<br\s*\/?>/, "\n")&.strip || "Não encontrada"

    dados
  rescue => e
    puts "Erro ao buscar #{codigo}: #{e.message}"
    nil
  end
end

def atualizar_banco_disciplinas
  db = setup_database(DB_FILE)
  puts "\nDigite os códigos das disciplinas separados por vírgula ou espaço (ou 'sair' para terminar):"
  print "> "
  entrada = gets.chomp
  return if entrada.downcase == 'sair'

  codigos = entrada.split(/[\s,]+/).reject(&:empty?)
  codigos.each do |codigo|
    if codigo.match?(/^\d+$/)
      dados = extrair_dados_disciplina(codigo)
      salvar_disciplina(db, dados)
    else
      puts "Código '#{codigo}' inválido — apenas números são aceitos."
    end
  end

  db.close
  puts "\n📘 Atualização concluída!"
end
