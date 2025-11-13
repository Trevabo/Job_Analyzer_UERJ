#!/usr/bin/env ruby

require 'httparty'
require 'json'

#Função para buscar vagas de emprego na Jobicy
def search_jobicy_jobs(query)
  url = "https://jobicy.com/api/v2/remote-jobs"
  params = {
    tag: query, # 'tag' é o parâmetro de busca da Jobicy
    count: 20   # Limita a 20 resultados
  }

  begin
    # Faz a requisição para a API
    response = HTTParty.get(url, query: params, format: :json)

    # Verifica se a requisição foi bem-sucedida
    if response.success?
      return response.parsed_response
    else
      # Retorna um erro se a API falhar
      return { "error" => "Falha ao acessar a API. Código: #{response.code}" }
    end
  rescue HTTParty::Error, SocketError => e
    # Retorna um erro se houver problema de conexão
    return { "error" => "Erro de conexão: #{e.message}" }
  end
end

#--- Início do programa interativo ---
#Pede ao usuário para digitar o cargo ou tecnologia
print "Digite o cargo ou tecnologia remota que deseja pesquisar (ex: Ruby, Python, Design): "
user_query = gets.chomp

puts "\nBuscando vagas remotas para '#{user_query}' via Jobicy..."
results = search_jobicy_jobs(user_query)

#A Jobicy retorna os resultados dentro da chave 'jobs'
if results && results['jobs'] && !results['jobs'].empty?
  puts "\n Vagas encontradas:"
  results['jobs'].each_with_index do |job, index|
    puts "#{index + 1}. Título: #{job['jobTitle']}"
    puts "   Empresa: #{job['companyName']}"
    puts "   Local: #{job['jobGeo']}" # Geralmente 'Remote' ou especifica regiões
    puts "   Link: #{job['url']}"
    puts "---"
  end
else
  # Informa ao usuário caso não encontre vagas ou ocorra um erro
  puts "\n Nenhuma vaga encontrada para esta pesquisa."
  if results && results['error']
    puts "   Motivo do erro: #{results['error']}"
  end
end