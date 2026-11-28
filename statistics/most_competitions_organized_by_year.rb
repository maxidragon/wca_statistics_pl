require_relative "../core/grouped_statistic"

class MostCompetitionsOrganizedByYear < GroupedStatistic
  def initialize
    @title = "Most competitions organized each year"
    @category = :organizing
    @table_header = { "Organized" => :right, "Person" => :left }
  end

  def query
    <<-SQL
      SELECT
        year,
        organized_count,
        CASE
          WHEN user.wca_id IS NOT NULL THEN CONCAT('[', user.name, '](https://www.worldcubeassociation.org/persons/', user.wca_id, ')')
          ELSE user.name
        END AS person_link
      FROM (
        SELECT
          YEAR(competition.start_date) year,
          COUNT(DISTINCT competition_id) organized_count,
          organizer_id
        FROM competition_organizers
        JOIN competitions competition ON competition.id = competition_id
        WHERE show_at_all = 1 AND cancelled_at IS NULL AND start_date < CURDATE()
        GROUP BY organizer_id, year
      ) AS organized_count_by_user
      JOIN users user ON user.id = organizer_id AND user.country_iso2 = 'PL'
      ORDER BY year DESC, organized_count DESC
    SQL
  end

  def transform(query_results)
    query_results
      .group_by { |row| row["year"] }
      .map do |year, rows|
        person_rows = rows.map { |row| [row["organized_count"], row["person_link"]] }
        [year, person_rows]
      end
  end
end
