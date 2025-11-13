# main.rb
#!/usr/bin/env ruby
require 'httparty'
require 'json'
require 'dotenv/load'
require 'sqlite3'
require_relative 'scraper_uerj'
require_relative 'job_analyzer'  # <--- novo require

GEMINI_ENDPOINT = "https://generativelanguage.googleapis.com/v1beta/models/gemini-2.0-flash:generateContent"
API_KEY = ENV['GEMINI_API_KEY']
DB_FILE = 'ementas_uerj.db'

# =====================================================
# LEITURA DO BANCO (para análise)
# =====================================================
def get_academic_context
  db = SQLite3::Database.new(DB_FILE)
  db.results_as_hash = true
  rows = db.execute('SELECT nome_disciplina, ementa, objetivos FROM disciplinas')
  db.close

  rows.map do |r|
    <<~DISC
    --- #{r['nome_disciplina']} ---
    Ementa: #{r['ementa']}
    Objetivos: #{r['objetivos']}
    DISC
  end.join("\n\n")
end

# =====================================================
# ANÁLISE COM GEMINI
# =====================================================
def analyze_skills_gap(academic_context, industry_keywords, api_key)
  require 'net/http'
  require 'uri'

  puts "\nIniciando a análise com a IA Gemini..."

  vaga_texto = industry_keywords.downcase
  area = case vaga_texto
  when /security|ciber|cyber|infosec|pentest|forense|segurança/ then "Cybersecurity"
  when /data|ml|machine|ai|inteligência|analytics/ then "Data Science / IA"
  when /front|html|css|javascript|react|vue/ then "Front-End"
  when /back|java|python|node|ruby|api/ then "Back-End"
  when /cloud|aws|azure|gcp|devops|docker|kubernetes/ then "Cloud / DevOps"
  when /design|ui|ux|figma/ then "Design / UX"
  else "Tecnologia Geral"
  end

  prompt = <<~PROMPT
    Você é um especialista em carreiras de tecnologia e atua como consultor de formação universitária.
    Compare as disciplinas acadêmicas com as exigências de uma vaga.
    Retorne SOMENTE dois blocos de informações:
    1️⃣ "habilidades_cobertas" — o que o aluno aprende na faculdade que é útil para a vaga.
    2️⃣ "lacunas_de_conhecimento" — o que ele precisa estudar por fora.
    Gere no formato JSON limpo, conforme abaixo:
    {
      "habilidades_cobertas": {
        "habilidade": ["disciplinas_relacionadas"]
      },
      "lacunas_de_conhecimento": {
        "habilidade": "justificativa breve"
      }
    }

    ### ÁREA DETECTADA ###
    #{area}

    ### DISCIPLINAS ###
    #{academic_context}

    ### DESCRIÇÃO DAS VAGAS ###
    #{industry_keywords}
  PROMPT

  uri = URI("#{GEMINI_ENDPOINT}?key=#{api_key}")
  headers = { "Content-Type" => "application/json" }
  body = { contents: [{ parts: [{ text: prompt }] }] }.to_json

  http = Net::HTTP.new(uri.host, uri.port)
  http.use_ssl = true
  response = http.post(uri.request_uri, body, headers)
  json_response = JSON.parse(response.body)

  text = json_response.dig("candidates", 0, "content", "parts", 0, "text")
  raise "Erro: resposta da API vazia ou inválida" if text.nil? || text.empty?

  clean_text = text[/{.*}/m]
  JSON.parse(clean_text)
rescue => e
  puts "❌ Erro na análise: #{e.message}"
  nil
end

# =====================================================
# EXIBE RESULTADOS FORMATADOS
# =====================================================
def display_results(analysis)
  return puts "❌ Nenhuma análise disponível." unless analysis

  puts "\n" + "=" * 50
  puts "      ANÁLISE DE LACUNAS DE HABILIDADES"
  puts "=" * 50 + "\n"

  puts "✅ O QUE VOCÊ JÁ ESTUDA NA FACULDADE"
  puts "-" * 70
  analysis['habilidades_cobertas']&.each do |habilidade, disciplinas|
    puts "• #{habilidade}"
    puts "  ↳ Disciplinas: #{disciplinas.join(', ')}"
  end

  puts "\n⚠️  O QUE VOCÊ DEVE ESTUDAR POR FORA"
  puts "-" * 70
  analysis['lacunas_de_conhecimento']&.each do |habilidade, justificativa|
    puts "• #{habilidade}"
    puts "  ↳ #{justificativa}\n\n"
  end
end

# =====================================================
# MAIN
# =====================================================
def main
  puts "==============================="
  puts "   ANALISADOR DE CARREIRA UERJ"
  puts "==============================="
  puts "\nEscolha uma opção:"
  puts "1️⃣  Analisar um cargo/tecnologia"
  puts "2️⃣  Atualizar banco de disciplinas"
  print "> "
  opcao = gets.chomp

  case opcao
  when "2"
    atualizar_banco_disciplinas
  when "1"
    print "\nDigite o cargo ou tecnologia (ex: Data Engineer, Ruby): "
    query = gets.chomp
    academic_context = get_academic_context
    vagas = search_jobicy_jobs(query)

    if vagas.nil? || vagas['jobs'].empty?
      puts "Nenhuma vaga encontrada."
      return
    end

    descricoes = vagas['jobs'].map { |j| scrape_clean_text_from_job(j['url']) }.join("\n\n")
    analysis = analyze_skills_gap(academic_context, descricoes, API_KEY)
    display_results(analysis)
  else
    puts "Opção inválida. Encerrando."
  end
end

main if __FILE__ == $PROGRAM_NAME
