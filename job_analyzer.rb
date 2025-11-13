#!/usr/bin/env ruby

# --- DEPENDÊNCIAS ---
# Precisamos das bibliotecas de ambos os scripts.
require 'httparty'
require 'json'
require 'open-uri'
require 'nokogiri'

# --- FUNÇÃO DO WEB SCRAPER ---
# Esta função foi copiada diretamente do seu 'scraper_jobicy.rb'.
# Ela extrai o texto limpo e estruturado de uma única URL de vaga.
def scrape_clean_text_from_job(url)
  puts "\n-> Extraindo detalhes de: #{url}"

  begin
    html = URI.open(url).read
    doc = Nokogiri::HTML(html)
    
    container_div = doc.at('div.rich-text')
    
    if container_div.nil?
      # Retorna uma mensagem de aviso em vez de imprimir diretamente.
      return "[AVISO: Não foi possível encontrar a seção <div class=\"rich-text\"> na página.]"
    end
    
    processed_text_blocks = []
    elements = container_div.css('h2, h3, h4, p, ul, ol')
    
    elements.each do |element|
      text = element.text.strip
      next if text.empty?

      case element.name
      when 'h2', 'h3', 'h4'
        processed_text_blocks << "\n--- #{text.upcase} ---\n"
      when 'p'
        processed_text_blocks << text
      when 'ul', 'ol'
        list_items = element.css('li').map { |li| "- #{li.text.strip}" }
        processed_text_blocks << list_items.join("\n")
      end
    end
    
    return processed_text_blocks.join("\n\n")

  rescue OpenURI::HTTPError => e
    return "[ERRO: Falha ao acessar a URL da vaga: #{e.message}.]"
  rescue => e
    return "[ERRO: Ocorreu um erro inesperado durante o scraping: #{e.message}]"
  end
end

# --- FUNÇÃO DA API ---
# Esta função foi copiada diretamente do seu 'api.rb'.
# Ela busca uma lista de vagas com base em uma consulta.
def search_jobicy_jobs(query)
  url = "https://jobicy.com/api/v2/remote-jobs"
  params = {
    tag: query,
    count: 10 # Mantive em 10 para não sobrecarregar com muitas requisições
  }

  begin
    response = HTTParty.get(url, query: params, format: :json)
    if response.success?
      return response.parsed_response
    else
      return { "error" => "Falha ao acessar a API. Código: #{response.code}" }
    end
  rescue HTTParty::Error, SocketError => e
    return { "error" => "Erro de conexão: #{e.message}" }
  end
end

# --- BLOCO DE EXECUÇÃO PRINCIPAL (INTEGRAÇÃO) ---
if __FILE__ == $0
  puts "--- Analisador de Vagas Jobicy (API + Scraper) ---"
  print "Digite o cargo ou tecnologia remota que deseja pesquisar (ex: Ruby, Python, Design): "
  user_query = gets.chomp

  puts "\nBuscando vagas remotas para '#{user_query}' via Jobicy API..."
  results = search_jobicy_jobs(user_query)

  if results && results['jobs'] && !results['jobs'].empty?
    puts "\nSUCESSO! #{results['jobs'].length} vagas encontradas. Extraindo detalhes..."
    
    # ### PONTO DA INTEGRAÇÃO ###
    # Itera sobre cada vaga encontrada pela API.
    results['jobs'].each_with_index do |job, index|
      puts "\n" + "="*60
      puts "## VAGA #{index + 1}: #{job['jobTitle']}"
      puts "## EMPRESA: #{job['companyName']}"
      puts "="*60
      
      # Chama a função de web scraping com a URL da vaga atual.
      job_url = job['url']
      scraped_description = scrape_clean_text_from_job(job_url)
      
      # Imprime a descrição extraída.
      puts scraped_description
    end
    
    puts "\n" + "="*60
    puts "Análise concluída."

  else
    puts "\nNenhuma vaga encontrada para esta pesquisa."
    if results && results['error']
      puts "   Motivo do erro: #{results['error']}"
    end
  end
end