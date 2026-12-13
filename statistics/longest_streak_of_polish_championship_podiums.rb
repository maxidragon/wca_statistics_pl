require_relative "../core/statistic"

class LongestStreakOfPolishChampionshipPodiums < Statistic
  def initialize
    @title = "Longest streak of Polish Championship podiums"
    @category = :podiums
    @note = "Podiums in the same event at consecutive Polish Championships. " \
            "Championships that did not hold the given event are ignored. " \
            "Places are counted among Polish citizens only, as for the championship title. " \
            "Results without any completed attempt are not eligible for podium. " \
            "Streaks that reach the most recent Polish Championship have no end."
    @table_header = {
      "Count" => :right, "Person" => :left, "Event" => :left,
      "Started at" => :left, "Ended at" => :left,
    }
  end

  def query
    <<-SQL
      SELECT
        event.name event_name,
        event.rank event_rank,
        competition.id competition_id,
        CONCAT('[', competition.cell_name, '](https://www.worldcubeassociation.org/competitions/', competition.id, ')') competition_link,
        CONCAT('[', person.name, '](https://www.worldcubeassociation.org/persons/', person.wca_id, ')') person_link,
        result.global_pos
      FROM results result
      JOIN championships championship ON championship.competition_id = result.competition_id
      JOIN competitions competition ON competition.id = result.competition_id
      JOIN events event ON event.id = result.event_id
      JOIN persons person ON person.wca_id = result.person_id AND person.sub_id = 1
      WHERE 1
        AND championship.championship_type = 'PL'
        AND result.round_type_id IN ('c', 'f')
        AND result.country_id = 'Poland'
        AND result.best > 0
      ORDER BY competition.start_date, event.rank, result.global_pos
    SQL
  end

  def transform(query_results)
    latest_competition_link = query_results.to_a.last["competition_link"]
    query_results
      .group_by { |result| result["event_name"] }
      .flat_map do |event_name, event_results|
        championships = event_results.group_by { |result| result["competition_id"] }.values
        podiums_by_person = championships.map do |final_results|
          final_results
            .map { |result| [result, place_among(final_results, result)] }
            .select { |_result, place| place <= 3 }
            .to_h { |result, place| [result["person_link"], [place, result["competition_link"]]] }
        end
        streaks_in_event(event_name, event_results.first["event_rank"], podiums_by_person)
      end
      .select { |streak| streak[:places].size >= 2 }
      .sort_by { |streak| [-streak[:places].size, streak[:places].sum, streak[:event_rank]] }
      .map do |streak|
        ended_at = streak[:last] == latest_competition_link ? "" : streak[:last]
        [streak[:places].size, streak[:person_link], streak[:event_name], streak[:first], ended_at]
      end
  end

  private

  # Rank among Polish citizens: ties share a place, like global_pos does.
  def place_among(final_results, result)
    1 + final_results.count { |other| other["global_pos"] < result["global_pos"] }
  end

  def streaks_in_event(event_name, event_rank, podiums_by_person)
    streaks = []
    current = {}
    podiums_by_person.each do |podiums|
      current.keys.reject { |person_link| podiums.key?(person_link) }.each do |person_link|
        streaks << current.delete(person_link)
      end
      podiums.each do |person_link, (place, competition_link)|
        current[person_link] ||= { person_link: person_link, event_name: event_name, event_rank: event_rank, places: [], first: competition_link }
        current[person_link][:places] << place
        current[person_link][:last] = competition_link
      end
    end
    streaks.concat(current.values)
  end
end
