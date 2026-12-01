require_relative "abstract/average_competition_size_by_role"

class AverageSizeOfCompetitionsDelegated < AverageCompetitionSizeByRole
  def initialize
    super(role: :delegate)
  end
end
