# job_analyzer.rb
require 'httparty'
require 'json'
require 'open-uri'
require 'nokogiri'

# --- BUSCA DE VAGAS (Jobicy) ---
def search_jobicy_jobs(query, limit = 5)
  url = "https://jobicy.com/api/v2/remote-jobs"
  params = { tag: query, count: limit }
  res = HTTParty.get(url, query: params, format: :json)
  return nil unless res.success?
  res.parsed_response
end

# --- LIMPEZA DO TEXTO DAS VAGAS ---
def scrape_clean_text_from_job(url)
  begin
    html = URI.open(url).read
    doc = Nokogiri::HTML(html)
    container_div = doc.at('div.rich-text')
    return "" if container_div.nil?

    blocks = container_div.css('h2, h3, h4, p, ul, ol').map do |el|
      text = el.text.strip
      next if text.empty?
      case el.name
      when 'h2', 'h3', 'h4' then "\n--- #{text.upcase} ---\n"
      when 'p' then text
      when 'ul', 'ol' then el.css('li').map { |li| "- #{li.text.strip}" }.join("\n")
      end
    end.compact

    blocks.join("\n\n")
  rescue
    ""
  end
end
