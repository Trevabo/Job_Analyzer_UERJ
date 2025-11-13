require 'dotenv/load'
require 'sqlite3'
require 'open3'
require 'json'

# --- Módulo 1: Constantes e Configuração ---
DB_PATH = 'ementas_uerj.db'.freeze
JOB_ANALYZER_SCRIPT_PATH = 'job_analyzer.rb'.freeze

# --- Módulo 2: Extração de Dados Acadêmicos ---
def get_academic_context(db_path)
  puts "Lendo dados acadêmicos de '#{db_path}'..."
  raise Errno::ENOENT, "Erro: O arquivo de banco de dados '#{db_path}' não foi encontrado." unless File.exist?(db_path)
  begin
    db = SQLite3::Database.new(db_path)
    db.results_as_hash = true
    rows = db.execute('SELECT nome_disciplina, ementa, objetivos FROM disciplinas')
    raise 'Nenhum dado encontrado no banco de dados.' if rows.empty?
    academic_context = rows.map do |row|
      <<~DISCIPLINA
        --- DISCIPLINA: #{row['nome_disciplina']} ---
        Ementa: #{row['ementa']}
        Objetivos: #{row['objetivos']}
      DISCIPLINA
    end.join("\n\n")
    puts 'Dados acadêmicos lidos com sucesso.'
    return academic_context
  rescue SQLite3::Exception => e
    raise "Erro ao acessar o banco de dados: #{e.message}."
  ensure
    db&.close
  end
end

# --- Módulo 3: Extração de Dados da Indústria (com script externo) ---
def get_industry_keywords(script_path, query)
  puts "\nExecutando o script de análise de vagas para '#{query}'..."
  raise Errno::ENOENT, "Erro: O script '#{script_path}' não foi encontrado." unless File.exist?(script_path)
  begin
    stdout, stderr, status = Open3.capture3('ruby', script_path, query)
    unless status.success?
      raise "O script '#{script_path}' falhou.\nErro (stderr):\n#{stderr}"
    end
    puts 'Descrições das vagas coletadas com sucesso.'
    return stdout
  rescue Errno::ENOENT
    raise "Erro: O interpretador 'ruby' não foi encontrado no PATH."
  end
end

# --- Módulo 4: Análise com IA e Apresentação ---
require 'httparty'

def analyze_skills_gap(academic_context, industry_keywords, api_key)
  puts "\nIniciando a análise com a IA Gemini..."

  # ✅ Endpoint oficial da Gemini API (modelo 2.0 flash)
  url = "https://generativelanguage.googleapis.com/v1beta/models/gemini-2.0-flash:generateContent"

  prompt = <<~PROMPT
    Você é um Analista de Carreira e Especialista em Currículo Acadêmico. Sua tarefa é realizar uma análise de lacunas de habilidades.

    ### CONTEXTO ACADÊMICO (Ementas e Objetivos das Disciplinas) ###
    #{academic_context}

    ### DESCRIÇÕES DAS VAGAS (Requisitos de Vagas de Emprego) ###
    #{industry_keywords}

    ### TAREFA ###
    Com base nos dois contextos, gere DUAS listas em um objeto JSON. Sua resposta DEVE ser apenas o objeto JSON.
    1. 'habilidades_cobertas': Conhecimentos do currículo acadêmico relevantes para as vagas. Para cada um, liste as disciplinas relacionadas.
    2. 'lacunas_de_conhecimento': Conhecimentos exigidos pelas vagas que NÃO são cobertos pelo currículo. Para cada um, justifique por que o aluno deve estudar por fora.
  PROMPT

  body = {
    contents: [
      { parts: [{ text: prompt }] }
    ]
  }

  begin
    response = HTTParty.post(
      url,
      headers: {
        'Content-Type' => 'application/json',
        'X-goog-api-key' => api_key  # ✅ forma correta de autenticar
      },
      body: body.to_json
    )

    unless response.code == 200
      raise "Erro HTTP #{response.code}: #{response.body}"
    end

    # Extrai o texto retornado
    raw_text = response.parsed_response.dig('candidates', 0, 'content', 'parts', 0, 'text') || ""

    first_brace = raw_text.index('{')
    last_brace = raw_text.rindex('}')
    raise "Nenhum JSON detectado na resposta." unless first_brace && last_brace

    json_string = raw_text[first_brace..last_brace]
    JSON.parse(json_string)
  rescue JSON::ParserError
    raise 'Erro: A API não retornou um JSON válido. Tente novamente.'
  rescue StandardError => e
    raise "Erro ao comunicar com a API Gemini: #{e.message}"
  end
end


def display_results(analysis)
  puts "\n" + '=' * 60
  puts '        ANÁLISE DE LACUNAS DE HABILIDADES        '
  puts '=' * 60 + "\n"

  # =====================================================
  # SEÇÃO 1: HABILIDADES COBERTAS
  # =====================================================
  puts "✅  O QUE VOCÊ VAI APRENDER NA FACULDADE (RELEVANTE PARA A VAGA)"
  puts '-' * 60

  habilidades = analysis['habilidades_cobertas']

  if habilidades.nil? || habilidades.empty?
    puts "  Nenhuma habilidade coberta foi identificada.\n\n"
  elsif habilidades.is_a?(String)
    puts "  • #{habilidades}\n\n"
  elsif habilidades.is_a?(Hash)
    habilidades.each do |habilidade, disciplinas|
      puts "  🧩  #{habilidade}"
      if disciplinas.is_a?(Array)
        disciplinas.each { |disc| puts "     ↳ #{disc}" }
      else
        puts "     ↳ #{disciplinas}"
      end
      puts
    end
  elsif habilidades.is_a?(Array)
    habilidades.each do |item|
      if item.is_a?(Hash)
        habilidade = item['habilidade'] || 'N/A'
        disciplinas = Array(item['disciplinas_relacionadas']).join(', ')
        puts "  🧩  #{habilidade}"
        puts "     ↳ Disciplinas: #{disciplinas}\n\n"
      else
        puts "  • #{item}\n"
      end
    end
  else
    puts "  • #{habilidades.inspect}\n"
  end

  # =====================================================
  # SEÇÃO 2: LACUNAS DE CONHECIMENTO
  # =====================================================
  puts "\n⚠️  O QUE VOCÊ DEVE ESTUDAR POR FORA"
  puts '-' * 60

  lacunas = analysis['lacunas_de_conhecimento']

  if lacunas.nil? || lacunas.empty?
    puts "  Nenhuma lacuna de conhecimento foi identificada.\n\n"
  elsif lacunas.is_a?(String)
    puts "  • #{lacunas}\n\n"
  elsif lacunas.is_a?(Hash)
    lacunas.each do |habilidade, justificativa|
      puts "  🚀  #{habilidade}"
      if justificativa.is_a?(String)
        puts "     ↳ #{justificativa.strip}\n\n"
      elsif justificativa.is_a?(Array)
        justificativa.each { |j| puts "     ↳ #{j}" }
        puts
      else
        puts "     ↳ #{justificativa.inspect}\n\n"
      end
    end
  elsif lacunas.is_a?(Array)
    lacunas.each do |item|
      if item.is_a?(Hash)
        habilidade = item['habilidade'] || 'N/A'
        justificativa = item['justificativa'] || 'N/A'
        puts "  🚀  #{habilidade}"
        puts "     ↳ #{justificativa}\n\n"
      else
        puts "  • #{item}\n"
      end
    end
  else
    puts "  • #{lacunas.inspect}\n"
  end

  puts '=' * 60 + "\n"
end

# --- Bloco de Execução Principal ---
def main
  api_key = "AIzaSyCXy__oKlC5e-eOWj191CQQhbis5365a4Y"
  unless api_key
    warn "Erro: A variável de ambiente GEMINI_API_KEY não foi encontrada."
    exit(1)
  end

  # 1. Obter contexto acadêmico
  academic_data = get_academic_context(DB_PATH)

  # 2. Interagir com o usuário
  puts "\nDigite o cargo ou tecnologia que deseja pesquisar (ex: Engenheiro De Dados, Python):"
  print "> "
  user_query = gets.chomp

  # 3. Obter contexto da indústria usando o script externo
  industry_data = get_industry_keywords(JOB_ANALYZER_SCRIPT_PATH, user_query)

  if industry_data.strip.empty?
    puts "Nenhuma vaga encontrada para '#{user_query}'."
    exit(0)
  end

  # 4. Analisar e exibir
  analysis_result = analyze_skills_gap(academic_data, industry_data, api_key)
  puts 'Análise concluída com sucesso.'
  display_results(analysis_result)

rescue StandardError => e
  warn "\nERRO CRÍTICO: #{e.message}"
  exit(1)
end

main if __FILE__ == $PROGRAM_NAME