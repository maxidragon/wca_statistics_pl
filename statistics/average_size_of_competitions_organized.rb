require_relative "abstract/average_competition_size_by_role"

class AverageSizeOfCompetitionsOrganized < AverageCompetitionSizeByRole
  def initialize
    super(role: :organizer)
  end
end
