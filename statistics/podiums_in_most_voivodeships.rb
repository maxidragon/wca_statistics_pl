require_relative "../core/grouped_statistic"
require_relative "../core/voivodeships"

class PodiumsInMostVoivodeships < GroupedStatistic
  include Voivodeships

  def initialize
    @title = "Podiums in most voivodeships"
    @category = :podiums
    @note = "Podiums in any event at competitions held in Poland, counted once per voivodeship. " \
            "Places are taken from the final results, foreign competitors included. " \
            "Results without any completed attempt are not eligible for podium. " \
            "Voivodeships are inferred from competition coordinates. " \
            "People with the same number of voivodeships are ordered by who reached it first."
    @table_header = {
      "Person" => :left,
      "Voivodeships" => :right,
      "Missing" => :right,
      "Missing voivodeships" => :left,
      "Last new voivodeship at" => :left,
    }
  end

  def query
    <<-SQL
      SELECT
        CONCAT('[', person.name, '](https://www.worldcubeassociation.org/persons/', person.wca_id, ')') person_link,
        CONCAT('[', competition.cell_name, '](https://www.worldcubeassociation.org/competitions/', competition.id, ')') competition_link,
        competition.latitude / 1000000.0 latitude,
        competition.longitude / 1000000.0 longitude,
        competition.end_date,
        result.global_pos place
      FROM results result
      JOIN round_types round_type ON round_type.id = result.round_type_id
      JOIN persons person ON person.wca_id = result.person_id AND person.sub_id = 1 AND person.country_id = 'Poland'
      JOIN competitions competition ON competition.id = result.competition_id
      WHERE 1
        AND competition.country_id = 'Poland'
        AND round_type.final = 1
        AND result.global_pos <= 3
        AND result.best > 0
      GROUP BY person.wca_id, person.name, competition.id, result.global_pos
      ORDER BY competition.end_date, competition.start_date, competition.id, person.name
    SQL
  end

  def transform(query_results)
    podiums = query_results.to_a
    voivodeships = podiums
      .uniq { |podium| podium["competition_link"] }
      .to_h { |podium| [podium["competition_link"], voivodeship_for(podium["latitude"], podium["longitude"])] }
    podiums = podiums
      .map { |podium| podium.merge("voivodeship" => voivodeships[podium["competition_link"]]) }
      .select { |podium| podium["voivodeship"] }
    [
      ["Podiums", ranking(podiums)],
      ["Gold medals", ranking(podiums.select { |podium| podium["place"] == 1 })],
      ["Silver medals", ranking(podiums.select { |podium| podium["place"] == 2 })],
      ["Bronze medals", ranking(podiums.select { |podium| podium["place"] == 3 })],
    ]
  end

  private

  # Expects podiums in chronological order, so the first one in each voivodeship is kept.
  def ranking(podiums)
    podiums
      .group_by { |podium| podium["person_link"] }
      .map { |person_link, person_podiums| [person_link, person_podiums.uniq { |podium| podium["voivodeship"] }] }
      .sort_by { |person_link, firsts| [-firsts.size, firsts.last["end_date"], person_link] }
      .first(20)
      .map do |person_link, firsts|
        missing = ALL - firsts.map { |podium| podium["voivodeship"] }
        [person_link, firsts.size, missing.size, missing.join(", "), firsts.last["competition_link"]]
      end
  end
end
