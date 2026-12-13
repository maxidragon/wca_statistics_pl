require_relative "../core/statistic"

class PolishChampionshipPodiumsByPerson < Statistic
  def initialize
    @title = "Polish Championship podiums by person"
    @category = :podiums
    @table_header = { "Person" => :left, "Gold" => :center, "Silver" => :center, "Bronze" => :center, "Total" => :center }
  end

  def query
    <<-SQL
      SELECT
        CONCAT('[', person.name, '](https://www.worldcubeassociation.org/persons/', person.wca_id, ')') person_link,
        CONCAT('**', gold_medals, '**'),
        silver_medals,
        bronze_medals,
        gold_medals + silver_medals + bronze_medals total
      FROM (
        SELECT
          person_id,
          SUM(IF(polish_pos = 1, 1, 0)) gold_medals,
          SUM(IF(polish_pos = 2, 1, 0)) silver_medals,
          SUM(IF(polish_pos = 3, 1, 0)) bronze_medals
        FROM (
          -- Place among Polish citizens only, as for the championship title; ties share a place.
          SELECT
            person_id,
            RANK() OVER (PARTITION BY result.competition_id, event_id ORDER BY global_pos) polish_pos
          FROM results result
          JOIN championships ON championships.competition_id = result.competition_id
          WHERE 1
            AND round_type_id IN ('c', 'f')
            AND best > 0
            AND result.country_id = 'Poland'
            AND championship_type = 'PL'
        ) AS polish_results
        GROUP BY person_id
      ) AS medals_by_country
      JOIN persons person ON person.wca_id = person_id AND sub_id = 1
      WHERE gold_medals + silver_medals + bronze_medals > 0
      ORDER BY gold_medals DESC, silver_medals DESC, bronze_medals DESC, person.name
    SQL
  end
end
