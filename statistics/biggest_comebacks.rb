require_relative "../core/grouped_statistic"

class BiggestComebacks < GroupedStatistic
  MIN_PREVIOUS_PLACE = 8

  def initialize
    @title = "Biggest comebacks"
    @category = :podiums
    @note = "Finals won by Polish competitors, anywhere in the world, with the winner's place in the round before the final. " \
            "Finals without a preceding round are ignored. " \
            "For Dual Rounds, the combined place from both rounds is used."
    @table_header = {
      "Previous place" => :center, "Finalists" => :center, "Person" => :left, "Event" => :left, "Competition" => :left,
    }
  end

  # STRAIGHT_JOIN keeps the join order starting from the few Polish wins;
  # left to itself, the optimizer may scan the whole results table.
  def query
    <<-SQL
      WITH previous_results AS (
        SELECT STRAIGHT_JOIN
          final_result.competition_id,
          final_result.event_id,
          final_result.person_id,
          person.name,
          final_result.round_type_id final_round_type_id,
          previous_result.round_type_id previous_round_type_id,
          previous_result.global_pos previous_place,
          ROW_NUMBER() OVER (PARTITION BY final_result.id ORDER BY previous_round_type.rank DESC) round_order
        FROM persons person
        JOIN results final_result ON final_result.person_id = person.wca_id
        JOIN round_types final_round_type ON final_round_type.id = final_result.round_type_id
        JOIN results previous_result ON previous_result.person_id = final_result.person_id
          AND previous_result.competition_id = final_result.competition_id
          AND previous_result.event_id = final_result.event_id
        JOIN round_types previous_round_type ON previous_round_type.id = previous_result.round_type_id
          AND previous_round_type.rank < final_round_type.rank
        WHERE 1
          AND person.country_id = 'Poland'
          AND person.sub_id = 1
          AND final_round_type.final = 1
          AND final_result.global_pos = 1
          AND final_result.best > 0
          -- A B final is not a way into the final.
          AND previous_result.round_type_id != 'b'
      ),
      comebacks AS (
        SELECT * FROM previous_results WHERE round_order = 1 AND previous_place > 1
      ),
      comebacks_with_finalists AS (
        SELECT STRAIGHT_JOIN
          comeback.competition_id,
          comeback.event_id,
          comeback.person_id,
          comeback.name,
          comeback.previous_place,
          COUNT(*) finalists_count,
          MAX(finalist_previous_result.global_pos) lowest_previous_place
        FROM comebacks comeback
        JOIN results finalist ON finalist.competition_id = comeback.competition_id
          AND finalist.event_id = comeback.event_id
          AND finalist.round_type_id = comeback.final_round_type_id
        LEFT JOIN results finalist_previous_result ON finalist_previous_result.person_id = finalist.person_id
          AND finalist_previous_result.competition_id = finalist.competition_id
          AND finalist_previous_result.event_id = finalist.event_id
          AND finalist_previous_result.round_type_id = comeback.previous_round_type_id
        GROUP BY comeback.competition_id, comeback.event_id, comeback.person_id, comeback.name, comeback.previous_place
      )
      SELECT
        previous_place,
        finalists_count,
        previous_place = lowest_previous_place lowest_among_finalists,
        CONCAT('[', comeback.name, '](https://www.worldcubeassociation.org/persons/', person_id, ')') person_link,
        event.name event_name,
        CONCAT('[', competition.cell_name, '](https://www.worldcubeassociation.org/competitions/', competition.id, '/results/all#e', event_id, ')') competition_link
      FROM comebacks_with_finalists comeback
      JOIN competitions competition ON competition.id = competition_id
      JOIN events event ON event.id = event_id
      WHERE previous_place >= #{MIN_PREVIOUS_PLACE} OR previous_place = lowest_previous_place
      ORDER BY previous_place DESC, finalists_count DESC, competition.start_date, event.rank, comeback.name
    SQL
  end

  def transform(query_results)
    lowest_among_finalists = query_results.select { |result| result["lowest_among_finalists"] == 1 }
    lowest_places = query_results.select { |result| result["previous_place"] >= MIN_PREVIOUS_PLACE }
    [
      ["Won as the lowest-ranked finalist", rows(lowest_among_finalists), @table_header,
       "The winner had the lowest place in the previous round among everyone who competed in the final."],
      ["Won from #{MIN_PREVIOUS_PLACE}th place or lower", rows(lowest_places), @table_header,
       "All wins after such a place in the previous round, also when someone ranked lower competed in the final."],
    ]
  end

  private

  def rows(results)
    results.map do |result|
      result.values_at("previous_place", "finalists_count", "person_link", "event_name", "competition_link")
    end
  end
end
