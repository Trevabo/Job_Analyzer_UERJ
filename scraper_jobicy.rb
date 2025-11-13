#!/usr/bin/env ruby

require 'open-uri'
require 'nokogiri'

def scrape_clean_text_from_job(url)
  puts "\nAcessando a página: #{url}"

  begin
    html = URI.open(url).read
    doc = Nokogiri::HTML(html)
    
    # 1. Alvo: o contêiner principal <div class="rich-text">.
    container_div = doc.at('div.rich-text')
    
    if container_div.nil?
      puts "AVISO: Não foi possível encontrar a seção <div class=\"rich-text\"> na página."
      return ""
    end
    
    puts "SUCESSO: Contêiner 'div.rich-text' encontrado. Iniciando extração precisa de texto..."
    
    # 2. Array para armazenar os blocos de texto já formatados.
    processed_text_blocks = []
    
    # 3. Seleciona todos os elementos de conteúdo principais dentro do contêiner.
    #    Isso captura a estrutura da vaga (títulos, parágrafos, listas).
    elements = container_div.css('h2, h3, h4, p, ul, ol')
    
    # 4. Itera sobre cada elemento para formatá-lo individualmente.
    elements.each do |element|
      # Remove qualquer espaço em branco inútil do texto do elemento.
      text = element.text.strip
      next if text.empty? # Pula elementos que não contêm texto.

      case element.name
      when 'h2', 'h3', 'h4'
        # Formata cabeçalhos para se destacarem.
        processed_text_blocks << "\n--- #{text.upcase} ---\n"
      when 'p'
        # Adiciona parágrafos diretamente.
        processed_text_blocks << text
      when 'ul', 'ol'
        # Para listas, processa cada item (<li>) individualmente.
        list_items = element.css('li').map do |li|
          "- #{li.text.strip}" # Adiciona um marcador de lista.
        end
        # Junta os itens da lista com quebras de linha.
        processed_text_blocks << list_items.join("\n")
      end
    end
    
    # 5. Junta todos os blocos de texto formatados com duas quebras de linha entre eles,
    #    criando um espaçamento limpo entre parágrafos, listas e títulos.
    return processed_text_blocks.join("\n\n")

  rescue OpenURI::HTTPError => e
    puts "ERRO: Falha ao acessar a URL: #{e.message}."
    return nil
  rescue => e
    puts "ERRO: Ocorreu um erro inesperado: #{e.message}"
    return nil
  end
end

# --- Bloco de Execução Principal ---
if __FILE__ == $0
  puts "--- Extrator de Texto Estruturado de Vagas (Jobicy) ---"
  print "Cole a URL da página que você deseja analisar: "
  url = gets.chomp

  if url.nil? || url.strip.empty?
    puts "Nenhuma URL foi fornecida."
  else
    extracted_content = scrape_clean_text_from_job(url)

    if extracted_content && !extracted_content.empty?
      puts "\n" + "="*50
      puts "CONTEÚDO EXTRAÍDO COM SUCESSO"
      puts "="*50
      puts extracted_content
      puts "\n" + "="*50
    elsif extracted_content
      puts "\nANÁLISE CONCLUÍDA: Nenhum texto foi extraído. Verifique se a URL contém os elementos procurados."
    end
  end
end